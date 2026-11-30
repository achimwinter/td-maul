class_name RngStreams
extends RefCounted
## Deterministische Zufallsströme aus dem Run-Seed (ADR-0004/0008).
## Eigener Integer-PRNG (splitmix64). Niemals randi()/randf() in der Sim nutzen.
## Jeder benannte Stream (z.B. "waves", "loot", "combat") ist unabhängig,
## so verändert zusätzlicher Verbrauch in einem Stream die anderen nicht.

var _seed: int
var _state := {}

func _init(run_seed: int) -> void:
	_seed = run_seed

func next_u32(stream: String) -> int:
	if not _state.has(stream):
		_state[stream] = _seed ^ _hash_name(stream)
	var s: int = _state[stream] + -7046029254386353131  # 0x9E3779B97F4A7C15
	_state[stream] = s
	var z := s
	z = (z ^ (z >> 30)) * -4658895280553007687  # 0xBF58476D1CE4E5B9
	z = (z ^ (z >> 27)) * -7723592293110705685  # 0x94D049BB133111EB
	z = z ^ (z >> 31)
	return z & 0xFFFFFFFF

## Ganzzahl in [0, n)
func range_int(stream: String, n: int) -> int:
	if n <= 0:
		return 0
	return next_u32(stream) % n

## Ganzzahl in [lo, hi]
func between(stream: String, lo: int, hi: int) -> int:
	if hi < lo:   # defensive: kein Modulo 0 bei fehlerhaften Daten
		return lo
	return lo + range_int(stream, hi - lo + 1)

## Zustand für Snapshots/Resync.
func get_state() -> Dictionary:
	return {"seed": _seed, "state": _state.duplicate()}

func set_state(d: Dictionary) -> void:
	_seed = d["seed"]
	_state = d["state"].duplicate()

static func _hash_name(name: String) -> int:
	var h := 1469598103934665603  # FNV-1a 64
	for i in name.length():
		h = (h ^ name.unicode_at(i)) * 1099511628211
	return h
