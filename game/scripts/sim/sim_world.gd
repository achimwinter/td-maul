class_name SimWorld
extends RefCounted
## Deterministische Simulation (ADR-0004/0005/0008). Kennt keine Nodes.
## Ablauf pro Tick: Commands dieses Ticks (sortiert) -> Entities in id-Reihenfolge -> Aufräumen -> tick++.

const TICKS_PER_SECOND := 30

var tick: int = 0
var rng: RngStreams
var entities: Array[SimEntity] = []
var gold: int = 0
var base_hp: int = 20

var _next_id: int = 1
var _pending: Dictionary = {}  # tick -> Array[Command]

func _init(run_seed: int) -> void:
	rng = RngStreams.new(run_seed)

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
