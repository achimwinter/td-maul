class_name SimWorld
extends RefCounted
## Deterministische Simulation (ADR-0004/0005/0008). Kennt keine Nodes.
## Ablauf pro Tick: Commands dieses Ticks (sortiert) -> Entities in id-Reihenfolge -> Aufräumen -> tick++.

const TICKS_PER_SECOND := 20   ## 1 Kachel/s = exakt 50/1000 Kachel pro Tick

var tick: int = 0
var run_seed: int = 0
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
var _content_hash := 0
var _upgrade_prices: Dictionary = {}   ## def_id -> Array: Preis je Upgrade-Stufe (reiner Cache, abgeleitet)

func _init(p_seed: int) -> void:
	run_seed = p_seed
	rng = RngStreams.new(p_seed)
	CommandCatalog.register_all()

## Spiel aus Regeldaten aufbauen (data/rules.json): Karte generieren, Startwerte, Wellen.
func setup(p_rules: Dictionary, p_shop: Dictionary = {}) -> void:
	rules = p_rules
	_content_hash = 0
	shop_defs = p_shop
	var m: Dictionary = rules["map"]
	map = MapDef.generate(rng, m["width"], m["height"], m["roads"], m["margin"])
	gold = rules["start_gold"]
	exp_needed = rules["levels"]["exp_base"]
	base_hp = rules["base_hp"]
	director = add_entity(WaveDirector.new(rules["wave"])) as WaveDirector

## Aktueller Preis eines Shop-Gegenstands (exponentiell je Kauf, ganzzahlig).
## Rein lesend (kein Cache-Schreiben).
func price_of(item_id: String) -> int:
	return _prices.get(item_id, shop_defs[item_id]["cost"])

## Preis-/Schwellenwachstum: mindestens +1, saturiert bei Fx.SAT.
static func _grow(v: int, permille: int) -> int:
	return mini(Fx.SAT, maxi(v + 1, Fx.mulpermille(v, permille)))

func record_purchase(item_id: String) -> void:
	var p := price_of(item_id)
	_prices[item_id] = _grow(p, int(shop_defs[item_id]["cost_growth_permille"]))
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
	var table: Array = _upgrade_prices.get(b.def_id, [])
	if table.is_empty():
		table = [int(shop_defs[b.def_id]["upgrade_cost"])]
		_upgrade_prices[b.def_id] = table
	var growth := int(shop_defs[b.def_id]["upgrade_growth_permille"])
	while table.size() <= b.level:   # inkrementell erweitern: O(1) amortisiert statt O(level) pro Aufruf
		table.append(_grow(table[-1], growth))
	return table[b.level]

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
		exp_needed = _grow(exp_needed, int(rules["levels"]["exp_growth_permille"]))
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

## Command für seinen Tick vormerken. Abgelehnt (false) werden: Commands in der Vergangenheit
## und Duplikate (gleicher Spieler/seq/Tick). Eine Obergrenze fuer Zukunfts-Ticks erzwingt die
## Netzschicht (LockstepSession), nicht die Sim (Tests/Bots planen Commands weit voraus).
## Lockstep (ADR-0014): Die Session darf nie einen verspaeteten Command liefern; sie stallt
## stattdessen und wertet ein false hier als schweren Fehler.
func submit(c: Command) -> bool:
	if c.tick < tick:
		return false
	if not _pending.has(c.tick):
		_pending[c.tick] = []
	for o in _pending[c.tick]:
		if o.player_id == c.player_id and o.seq == c.seq:
			return false
	_pending[c.tick].append(c)
	return true

static func _command_order(a: Command, b: Command) -> bool:
	if a.player_id != b.player_id:
		return a.player_id < b.player_id
	if a.seq != b.seq:
		return a.seq < b.seq
	return JSON.stringify(a.to_dict(), "", true) < JSON.stringify(b.to_dict(), "", true)

func step() -> void:
	if is_lost():
		return
	fired.clear()
	var cmds: Array = _pending.get(tick, [])
	cmds.sort_custom(SimWorld._command_order)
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
	h.add(content_hash())
	var ticks: Array = _pending.keys()
	ticks.sort()
	for t in ticks:
		var cmds: Array = _pending[t].duplicate()
		cmds.sort_custom(SimWorld._command_order)
		for c in cmds:
			h.add_string(JSON.stringify(c.to_dict(), "", true))
	for e in entities:
		for s in e.identity_strings():
			h.add_string(s)
	var rs := rng.get_state()
	var names: Array = rs["state"].keys()
	names.sort()
	for n in names:
		h.add(rs["state"][n])
	return h.value()

## Hash ueber den Datenstand (rules + shop). Wird im Start-Handshake verglichen und fliesst in
## den State-Hash ein: unterschiedliche Builds/JSON werden sofort erkannt.
func content_hash() -> int:
	if _content_hash == 0:
		var h := StateHash.new()
		h.add_string(JSON.stringify(rules, "", true))
		h.add_string(JSON.stringify(shop_defs, "", true))
		_content_hash = h.value()
		if _content_hash == 0:
			_content_hash = 1
	return _content_hash

static func content_hash_of(p_rules: Dictionary, p_shop: Dictionary) -> int:
	var h := StateHash.new()
	h.add_string(JSON.stringify(p_rules, "", true))
	h.add_string(JSON.stringify(p_shop, "", true))
	return h.value()

## Vollstaendiger Zustand (Resync, ADR-0014). Rules/Shop gehoeren nicht dazu (Handshake).
func to_dict() -> Dictionary:
	var ents := []
	for e in entities:
		var d := e.to_dict()
		if e is Enemy:
			d["road"] = map.roads.find(e.road)
		ents.append(d)
	var pend := {}
	for t in _pending:
		pend[t] = _pending[t].map(func(c): return c.to_dict())
	return {
		"seed": run_seed, "tick": tick, "gold": gold, "exp": exp, "kills": kills, "base_hp": base_hp,
		"level": level, "exp_needed": exp_needed, "exp_per_sec": exp_per_sec, "gold_per_sec": gold_per_sec,
		"pending_choices": pending_choices.duplicate(true), "buy_counts": buy_counts.duplicate(),
		"dmg_bonus": dmg_bonus.duplicate(), "prices": _prices.duplicate(), "next_id": _next_id,
		"rng": rng.get_state(), "entities": ents, "pending": pend,
	}

## Baut eine Welt aus Snapshot + Regeln/Shop (gleicher Datenstand wie der Absender!).
static func from_dict(d: Dictionary, p_rules: Dictionary, p_shop: Dictionary) -> SimWorld:
	var w := SimWorld.new(d["seed"])
	w.setup(p_rules, p_shop)   # erzeugt Karte (deterministisch aus dem Seed)
	w.entities.clear()
	w._building_cells.clear()
	w.tick = d["tick"]
	w.gold = d["gold"]
	w.exp = d["exp"]
	w.kills = d["kills"]
	w.base_hp = d["base_hp"]
	w.level = d["level"]
	w.exp_needed = d["exp_needed"]
	w.exp_per_sec = d["exp_per_sec"]
	w.gold_per_sec = d["gold_per_sec"]
	w.pending_choices = d["pending_choices"].duplicate(true)
	w.buy_counts = d["buy_counts"].duplicate()
	w.dmg_bonus = d["dmg_bonus"].duplicate()
	w._prices = d["prices"].duplicate()
	w._next_id = d["next_id"]
	w.rng.set_state(d["rng"])
	for ed in d["entities"]:
		var e: SimEntity
		match ed["kind"]:
			"wave_director":
				e = WaveDirector.new(p_rules["wave"])
				w.director = e
			"enemy":
				var en := Enemy.new(w.map.roads[ed["road"]])
				e = en
			"tower":
				e = Tower.new(p_shop[ed["def"]], Vector2i(ed["cx"], ed["cy"]), ed["owner"])
			"utility":
				e = Utility.new(p_shop[ed["def"]], Vector2i(ed["cx"], ed["cy"]), ed["owner"])
		e.load_dict(ed)
		w.entities.append(e)
		if e is Building:
			w._building_cells[e.cell] = e.id
	for t in d["pending"]:
		w._pending[t] = []
		for cd in d["pending"][t]:
			w._pending[t].append(Command.from_dict(cd))
	return w
