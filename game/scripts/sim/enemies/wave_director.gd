class_name WaveDirector
extends SimEntity
## Erzeugt Gegner nach Wellenplan. Plan wird einmal zu sortierten Spawn-Ereignissen aufgelöst.

var _events: Array = []  ## [tick, enemy_id], aufsteigend
var _next := 0

func _init(wave_data: Dictionary = {}) -> void:
	for g in wave_data.get("groups", []):
		for i in g["count"]:
			_events.append([g["start_tick"] + i * g["interval"], g["enemy"]])
	_events.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])

func kind() -> String:
	return "wave_director"

func step(world: SimWorld) -> void:
	while _next < _events.size() and _events[_next][0] <= world.tick:
		world.spawn_enemy(_events[_next][1])
		_next += 1

func finished() -> bool:
	return _next >= _events.size()

func state_ints() -> Array[int]:
	return [id, 1 if alive else 0, _next]
