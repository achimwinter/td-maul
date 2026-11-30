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

var _next_id: int = 1
var _pending: Dictionary = {}  # tick -> Array[Command]

func _init(run_seed: int) -> void:
	rng = RngStreams.new(run_seed)

## Spiel aus Regeldaten aufbauen (data/rules.json): Karte generieren, Startwerte, Wellen.
func setup(p_rules: Dictionary) -> void:
	rules = p_rules
	var m: Dictionary = rules["map"]
	map = MapDef.generate(rng, m["width"], m["height"], m["roads"], m["margin"])
	gold = rules["start_gold"]
	base_hp = rules["base_hp"]
	director = add_entity(WaveDirector.new(rules["wave"])) as WaveDirector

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
	var cmds: Array = _pending.get(tick, [])
	cmds.sort_custom(func(a: Command, b: Command) -> bool:
		if a.player_id != b.player_id:
			return a.player_id < b.player_id
		return a.seq < b.seq)
	for c in cmds:
		c.apply(self)
	_pending.erase(tick)
	for e in entities:  # Array-Reihenfolge == Erzeugungsreihenfolge
		if e.alive:
			e.step(self)
	entities = entities.filter(func(e: SimEntity) -> bool: return e.alive)
	tick += 1

func run(ticks: int) -> void:
	for i in ticks:
		step()

func state_hash() -> int:
	var h := StateHash.new()
	h.add_all([tick, gold, exp, kills, base_hp, _next_id, entities.size()])
	for e in entities:
		h.add_all(e.state_ints())
	var rs := rng.get_state()
	var names: Array = rs["state"].keys()
	names.sort()
	for n in names:
		h.add(rs["state"][n])
	return h.value()
