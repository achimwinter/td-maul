class_name SimWorld
extends RefCounted
## Deterministische Simulation (ADR-0004/0005/0008). Kennt keine Nodes.
## Ablauf pro Tick: Commands dieses Ticks (sortiert) -> Entities in id-Reihenfolge -> Aufräumen -> tick++.

const TICKS_PER_SECOND := 30

var tick: int = 0
var rng: RngStreams
var entities: Array[SimEntity] = []
var gold: int = 0
var map: MapDef
var enemy_defs: Dictionary = {}
var tower_defs: Dictionary = {}
var director: WaveDirector
var base_hp: int = 20

var _next_id: int = 1
var _pending: Dictionary = {}  # tick -> Array[Command]

func _init(run_seed: int) -> void:
	rng = RngStreams.new(run_seed)
	CommandCatalog.register_all()

## Level aufbauen: Karte, Gegnerdefinitionen und Wellenplan.
func setup(map_data: Dictionary, enemies: Dictionary, wave_data: Dictionary, towers: Dictionary = {}) -> void:
	map = MapDef.from_data(map_data)
	enemy_defs = enemies
	tower_defs = towers
	gold = map_data.get("start_gold", 0)
	base_hp = map_data.get("base_hp", base_hp)
	director = add_entity(WaveDirector.new(wave_data)) as WaveDirector

func spawn_enemy(def_id: String) -> Enemy:
	return add_entity(Enemy.new(enemy_defs[def_id], map)) as Enemy

func get_entity(entity_id: int) -> SimEntity:
	for e in entities:
		if e.id == entity_id:
			return e
	return null

func tower_at(cell: Vector2i) -> Tower:
	for e in entities:
		if e is Tower and e.cell == cell:
			return e
	return null

func enemy_count() -> int:
	var n := 0
	for e in entities:
		if e is Enemy:
			n += 1
	return n

func is_won() -> bool:
	return director != null and director.finished() and enemy_count() == 0 and base_hp > 0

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
	h.add_all([tick, gold, base_hp, _next_id, entities.size()])
	for e in entities:
		h.add_all(e.state_ints())
	var rs := rng.get_state()
	var names: Array = rs["state"].keys()
	names.sort()
	for n in names:
		h.add(rs["state"][n])
	return h.value()
