class_name RogueWaveDirector
extends RogueSimEntity
## Löst Wellen aus: alle `interval_ticks` eine Welle; pro Straße N Gegner im Abstand `spawn_gap_ticks`.
## Nur die HP steigt exponentiell (CORE_IDEA.md).

const MAX_HP := Fx.SAT   ## Obergrenze gegen int64-Ueberlauf (Issue #50/#38)

var _cfg: Dictionary
var _queue: Array = []        ## [tick, road_index, hp], aufsteigend nach Einfügung
var _next := 0                ## Index des nächsten Spawns in _queue (bereits getrimmt)
var _spawned := 0             ## Anzahl bereits getrimmter (abgearbeiteter) Einträge
var wave := 0                 ## Anzahl bereits gestarteter Wellen
var _hp_by_wave: Array[int] = []

func _init(wave_cfg: Dictionary = {}) -> void:
	_cfg = wave_cfg

func kind() -> String:
	return "wave_director"

func hp_for_wave(n: int) -> int:  ## n ab 0
	if _hp_by_wave.is_empty():
		_hp_by_wave.append(_cfg["hp0"])
	while _hp_by_wave.size() <= n:
		# saturiert bei Fx.SAT (kein int64-Überlauf im Endlos-Modus); ab dort wächst die HP nicht mehr
		var prev: int = _hp_by_wave[-1]
		_hp_by_wave.append(mini(Fx.SAT, maxi(prev, Fx.mulpermille(prev, _cfg["hp_growth_permille"]))))
	return _hp_by_wave[n]

## Starttick der nächsten (noch nicht gestarteten) Welle.
func next_wave_tick() -> int:
	return int(_cfg["first_tick"]) + wave * int(_cfg["interval_ticks"])

func enemies_for_wave(n: int) -> int:
	var every: int = _cfg["extra_every_waves"]
	return _cfg["enemies_base"] + (n / every if every > 0 else 0)   # 0 = keine Zusatzgegner (statt Division durch 0)

func step(world: RogueSimWorld) -> void:
	var t := world.tick
	var first: int = _cfg["first_tick"]
	var interval: int = maxi(1, _cfg["interval_ticks"])   # Schutz vor Modulo 0 bei fehlerhaften Daten
	if t >= first and (t - first) % interval == 0:
		var n := wave
		var hp := hp_for_wave(n)
		var cnt := enemies_for_wave(n)
		for i in cnt:
			for r in world.map.roads.size():
				_queue.append([t + i * _cfg["spawn_gap_ticks"], r, hp])
		wave += 1
	while _next < _queue.size() and _queue[_next][0] <= t:
		world.spawn_enemy(_queue[_next][1], _queue[_next][2])
		_next += 1
	if _next >= 64:   # abgearbeitete Einträge verwerfen (Queue wächst sonst unbegrenzt)
		_queue = _queue.slice(_next)
		_spawned += _next
		_next = 0

func state_ints() -> Array[int]:
	var a: Array[int] = [id, 1 if alive else 0, wave, _spawned + _next, _spawned + _queue.size()]
	for q in _queue.slice(_next):   # Warteschlange nach _next: bestimmt kuenftige Spawns
		a.append_array([q[0], q[1], q[2]])
	return a

func to_dict() -> Dictionary:
	var d := super.to_dict()
	d.merge({"wave": wave, "next": _spawned + _next, "queue": _queue.slice(_next), "hp": _hp_by_wave.duplicate()})
	return d

func load_dict(d: Dictionary) -> void:
	super.load_dict(d)
	wave = d["wave"]
	_spawned = d["next"]   # Snapshot enthält den ganzen Rest; Zähler = Gesamtzahl bereits abgearbeitet
	_next = 0
	_queue = d["queue"].duplicate(true)
	_hp_by_wave.clear()
	for h in d["hp"]:
		_hp_by_wave.append(h)
