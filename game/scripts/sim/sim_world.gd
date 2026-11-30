class_name SimWorld
extends RefCounted
## Deterministische Simulation (ADR-0004/0005/0008). Kennt keine Nodes.
## Ablauf pro Tick: Commands dieses Ticks (sortiert) -> Entities in id-Reihenfolge -> Aufräumen -> tick++.

const TICKS_PER_SECOND := 20   ## 1 Kachel/s = exakt 50/1000 Kachel pro Tick

var tick: int = 0
var rng: RngStreams
var entities: Array[SimEntity] = []
var gold: int = 0
var exp: int = 0
var kills: int = 0
var base_hp: int = 25
var rules: Dictionary = {}
var map: MapDef
var director: WaveDirector
var shop_defs: Dictionary = {}     ## id -> Definition (data/shop)
var buy_counts: Dictionary = {}    ## id -> bisherige Käufe (Preis steigt exponentiell)
var dmg_bonus: Dictionary = {}     ## Turmmodus -> Bonus in Promille (Level-up)
var level := 1
var exp_needed := 0
var exp_per_sec := 0
var gold_per_sec := 0
var pending_choices: Array = []    ## Warteschlange offener Level-up-Wahlen; je Eintrag 3 Options-ids
const LEVELUP_OPTIONS: Array[String] = ["exp_per_sec", "gold_per_sec", "dmg_single", "dmg_area"]
var fired: Array[int] = []         ## Turm-ids, die diesen Tick gefeuert haben (nur Darstellung)

var _next_id: int = 1
var _pending: Dictionary = {}  # tick -> Array[Command]
var _building_cells: Dictionary = {}  # Vector2i -> id
var _prices: Dictionary = {}

func _init(run_seed: int) -> void:
	rng = RngStreams.new(run_seed)
	CommandCatalog.register_all()

## Spiel aus Regeldaten aufbauen (data/rules.json): Karte generieren, Startwerte, Wellen.
func setup(p_rules: Dictionary, p_shop: Dictionary = {}) -> void:
	rules = p_rules
	shop_defs = p_shop
	var m: Dictionary = rules["map"]
	map = MapDef.generate(rng, m["width"], m["height"], m["roads"], m["margin"])
	gold = rules["start_gold"]
	exp_needed = rules["levels"]["exp_base"]
	base_hp = rules["base_hp"]
	director = add_entity(WaveDirector.new(rules["wave"])) as WaveDirector

## Aktueller Preis eines Shop-Gegenstands (exponentiell je Kauf, ganzzahlig).
func price_of(item_id: String) -> int:
	if not _prices.has(item_id):
		_prices[item_id] = shop_defs[item_id]["cost"]
	return _prices[item_id]

func record_purchase(item_id: String) -> void:
	var p := price_of(item_id)
	_prices[item_id] = maxi(p + 1, p * int(shop_defs[item_id]["cost_growth_permille"]) / 1000)
	buy_counts[item_id] = buy_counts.get(item_id, 0) + 1

func can_build_at(cell: Vector2i) -> bool:
	return map.is_buildable(cell) and not _building_cells.has(cell)

func place_building(def: Dictionary, cell: Vector2i, owner_id: int) -> Building:
	var b: Building
	if def["kind"] == "tower":
		b = Tower.new(def, cell, owner_id)
	else:
		b = Utility.new(def, cell, owner_id)
	add_entity(b)
	_building_cells[cell] = b.id
	return b

func building_at(cell: Vector2i) -> Building:
	return get_entity(_building_cells.get(cell, 0)) as Building

func damage_permille(mode: String) -> int:
	return 1000 + dmg_bonus.get(mode, 0)

func upgrade_price(b: Building) -> int:
	var def: Dictionary = shop_defs[b.def_id]
	var p: int = def["upgrade_cost"]
	for i in b.level:
		p = maxi(p + 1, p * int(def["upgrade_growth_permille"]) / 1000)
	return p

## Level-up-Wahl anwenden (Option aus der ältesten offenen Wahl).
func choose_levelup(index: int) -> bool:
	if pending_choices.is_empty() or index < 0 or index >= 3:
		return false
	var opt: String = pending_choices.pop_front()[index]
	var cfg: Dictionary = rules["levelup"]
	match opt:
		"exp_per_sec": exp_per_sec += cfg["exp_per_sec"]
		"gold_per_sec": gold_per_sec += cfg["gold_per_sec"]
		"dmg_single": dmg_bonus["single"] = dmg_bonus.get("single", 0) + cfg["damage_permille"]
		"dmg_area": dmg_bonus["area"] = dmg_bonus.get("area", 0) + cfg["damage_permille"]
	return true

func _check_level_up() -> void:
	while exp_needed > 0 and exp >= exp_needed:
		exp -= exp_needed
		level += 1
		exp_needed = maxi(exp_needed + 1, exp_needed * int(rules["levels"]["exp_growth_permille"]) / 1000)
		# 3 verschiedene Optionen (Fisher-Yates mit Stream "levelup")
		var pool := LEVELUP_OPTIONS.duplicate()
		for i in range(pool.size() - 1, 0, -1):
			var j := rng.range_int("levelup", i + 1)
			var t = pool[i]
			pool[i] = pool[j]
			pool[j] = t
		pending_choices.append(pool.slice(0, 3))

func spawn_enemy(road_index: int, hp: int) -> Enemy:
	var e: Dictionary = rules["enemy"]
	return add_entity(Enemy.new(map.roads[road_index], hp, e["speed"], e["damage"])) as Enemy

func on_enemy_killed(_e: Enemy) -> void:
	gold += rules["enemy"]["gold"]
	exp += rules["enemy"]["exp"]
	kills += 1

func wave_number() -> int:
	return director.wave if director != null else 0

func get_entity(entity_id: int) -> SimEntity:
	for e in entities:
		if e.id == entity_id:
			return e
	return null

func enemy_count() -> int:
	var n := 0
	for e in entities:
		if e is Enemy:
			n += 1
	return n

func is_lost() -> bool:
	return base_hp <= 0

func add_entity(e: SimEntity) -> SimEntity:
	e.id = _next_id
	_next_id += 1
	entities.append(e)
	return e

## Command für seinen Tick vormerken. Commands in der Vergangenheit werden abgelehnt.
func submit(c: Command) -> bool:
	if c.tick < tick:
		return false
	if not _pending.has(c.tick):
		_pending[c.tick] = []
	_pending[c.tick].append(c)
	return true

func step() -> void:
	if is_lost():
		return
	fired.clear()
	var cmds: Array = _pending.get(tick, [])
	cmds.sort_custom(func(a: Command, b: Command) -> bool:
		if a.player_id != b.player_id:
			return a.player_id < b.player_id
		return a.seq < b.seq)
	for c in cmds:
		c.apply(self)
	_pending.erase(tick)
	if tick > 0 and tick % TICKS_PER_SECOND == 0:
		gold += gold_per_sec
		exp += exp_per_sec
	for e in entities:  # Array-Reihenfolge == Erzeugungsreihenfolge
		if e.alive:
			e.step(self)
	_check_level_up()
	entities = entities.filter(func(e: SimEntity) -> bool: return e.alive)
	tick += 1

func run(ticks: int) -> void:
	for i in ticks:
		step()

func state_hash() -> int:
	var h := StateHash.new()
	h.add_all([tick, gold, exp, kills, base_hp, _next_id, entities.size()])
	h.add_all([level, exp_needed, exp_per_sec, gold_per_sec, pending_choices.size()])
	for ch in pending_choices:
		for o in ch:
			h.add(LEVELUP_OPTIONS.find(o))
	var ids: Array = buy_counts.keys()
	ids.sort()
	for k in ids:
		h.add(buy_counts[k])
	var modes: Array = dmg_bonus.keys()
	modes.sort()
	for k in modes:
		h.add(dmg_bonus[k])
	for e in entities:
		h.add_all(e.state_ints())
	var rs := rng.get_state()
	var names: Array = rs["state"].keys()
	names.sort()
	for n in names:
		h.add(rs["state"][n])
	return h.value()
