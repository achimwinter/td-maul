class_name WaveDirector
extends SimEntity
## Wellenablauf (CORE_IDEA.md): Bauphase (Timer in Ticks) -> Wellenphase -> Bauphase ...
## Je Welle genau ein Gegnertyp (rules.wave.cycle reihum, jede `boss_every`-te Welle der Boss) in
## konstanter Anzahl (Typ-Daten); nur die HP waechst exponentiell. Die Wellenphase endet, wenn alle
## Gegner gespawnt und tot/am Ziel sind. Sieg nach `win_wave` Wellen.

const MAX_HP := Fx.SAT   ## Obergrenze gegen int64-Ueberlauf
const PHASE_BUILD := 0
const PHASE_WAVE := 1

var _cfg: Dictionary
var _types: Array = []
var _type_index: Dictionary = {}   ## id -> Index in rules.enemy_types
var _queue: Array = []        ## [tick, type_index, hp], aufsteigend
var _next := 0                ## Index des nächsten Spawns in _queue
var wave := 0                 ## Anzahl bereits gestarteter Wellen
var phase := PHASE_BUILD
var timer := 0                ## Bauphase: verbleibende Ticks
var _hp_by_wave: Array[int] = []
var _external := false        ## Versus (ADR-0025): Wellen werden von aussen gestartet (`start_external`), kein Bauphasen-Timer, Wellen duerfen sich stapeln

func _init(wave_cfg: Dictionary = {}, enemy_types: Array = []) -> void:
	_cfg = wave_cfg
	_types = enemy_types
	for i in _types.size():
		_type_index[_types[i]["id"]] = i
	_external = bool(_cfg.get("external_start", false))
	if not _cfg.is_empty():
		timer = 0 if _external else _cfg["first_build_ticks"]

func kind() -> String:
	return "wave_director"

func hp_for_wave(n: int) -> int:  ## n ab 0
	if _hp_by_wave.is_empty():
		_hp_by_wave.append(_cfg["hp0"])
	while _hp_by_wave.size() <= n:
		var prev: int = _hp_by_wave[-1]
		_hp_by_wave.append(mini(Fx.SAT, maxi(prev, Fx.mulpermille(prev, _cfg["hp_growth_permille"]))))
	return _hp_by_wave[n]

## Typ-Index der Welle n (ab 0).
func type_for_wave(n: int) -> int:
	var every: int = _cfg["boss_every"]
	if every > 0 and (n + 1) % every == 0:
		return _type_index[_cfg["boss_type"]]
	if is_air_wave(n):
		return _type_index[_cfg["air_type"]]
	var cycle: Array = _cfg["cycle"]
	return _type_index[cycle[n % cycle.size()]]

## Luftwelle: jede `air_every`-te Welle (Daten), ein Boss hat Vorrang.
func is_air_wave(n: int) -> bool:
	var every: int = _cfg.get("air_every", 0)
	return every > 0 and (n + 1) % every == 0 and not is_boss_wave(n)

func is_boss_wave(n: int) -> bool:
	var every: int = _cfg["boss_every"]
	return every > 0 and (n + 1) % every == 0

## Extern gesteuert (Versus) gibt es keine Bauphase: Bauen/Verkaufen/Verbessern ist immer erlaubt.
func in_build_phase() -> bool:
	return _external or phase == PHASE_BUILD

func is_external() -> bool:
	return _external

## Extern gesteuert: nichts mehr zu spawnen (Aufruferin prueft zusaetzlich, ob Gegner leben).
func queue_empty() -> bool:
	return _next >= _queue.size()

func is_finished() -> bool:   ## alle Wellen gespielt (Sieg)
	if _external:
		return wave >= int(_cfg["win_wave"]) and queue_empty()
	return wave >= int(_cfg["win_wave"]) and phase == PHASE_BUILD

func step(world: SimWorld) -> void:
	if _external:
		_spawn_due(world)
		return
	if phase == PHASE_BUILD:
		if wave >= int(_cfg["win_wave"]):
			return
		timer -= 1
		if timer <= 0 or world.all_ready():   # Timer abgelaufen oder alle Spieler bereit
			_start_wave(world)
		return
	_spawn_due(world)
	if _next >= _queue.size() and world.enemies.is_empty():
		phase = PHASE_BUILD
		timer = _cfg["build_ticks"]
		_queue.clear()
		_next = 0
		world.events.append({"type": "wave_cleared", "wave": wave})
		world.pay_round_bonus(wave)
		world.offer_relics(wave)

func _spawn_due(world: SimWorld) -> void:
	while _next < _queue.size() and _queue[_next][0] <= world.tick:
		world.spawn_enemy(_queue[_next][1], _queue[_next][2])
		_next += 1

## Versus: naechste Welle jetzt starten, auch wenn noch Gegner/Spawns der vorigen offen sind (Wellen stapeln sich).
## false, wenn alle Wellen gestartet sind oder der Direktor nicht extern gesteuert wird.
func start_external(world: SimWorld) -> bool:
	if not _external or wave >= int(_cfg["win_wave"]):
		return false
	_start_wave(world)
	return true

func _start_wave(world: SimWorld) -> void:
	var n := wave
	var ti := type_for_wave(n)
	var def: Dictionary = _types[ti]
	var hp := maxi(1, Fx.mulpermille(hp_for_wave(n), def["hp_permille"]))
	# Gegnerstaerke je Spielerzahl (Daten `wave.hp_per_player_permille`, optional, Standard 0): +x Promille HP je zusaetzlichem
	# Roster-Spieler (Koop). Das Roster steht vor Tick 0 fest und ist im Snapshot; gespeichert wird nur das Ergebnis (HP je Gegner).
	var extra := maxi(0, world.roster.size() - 1) * int(_cfg.get("hp_per_player_permille", 0))
	if extra > 0:
		hp = maxi(1, Fx.mulpermille(hp, 1000 + extra))
	var gap: int = def.get("gap_ticks", _cfg["spawn_gap_ticks"])
	if _external:   # offene Spawns behalten, neue einsortieren (Tick, Typ, HP: gleiche Schluessel sind inhaltsgleich)
		_queue = _queue.slice(_next)
	else:
		_queue.clear()
	_next = 0
	for i in int(def["count"]):
		_queue.append([world.tick + i * gap, ti, hp])
	if _external:
		_queue.sort_custom(func(a: Array, b: Array) -> bool:
			return a[0] < b[0] if a[0] != b[0] else (a[1] < b[1] if a[1] != b[1] else a[2] < b[2]))
	wave += 1
	phase = PHASE_WAVE
	world.clear_ready()
	world.events.append({"type": "wave_started", "wave": wave, "enemy_type": def["id"]})
	_spawn_due(world)   # erster Gegner sofort

func state_ints() -> Array[int]:
	var a: Array[int] = [id, 1 if alive else 0, wave, phase, timer, _queue.size() - _next]
	for q in _queue.slice(_next):   # Warteschlange nach _next: bestimmt kuenftige Spawns
		a.append_array([q[0], q[1], q[2]])
	return a

func to_dict() -> Dictionary:
	var d := super.to_dict()
	d.merge({"wave": wave, "phase": phase, "timer": timer, "queue": _queue.slice(_next), "hp": _hp_by_wave.duplicate()})
	return d

func load_dict(d: Dictionary) -> void:
	super.load_dict(d)
	wave = d["wave"]
	phase = d["phase"]
	timer = d["timer"]
	_next = 0
	_queue = d["queue"].duplicate(true)
	_hp_by_wave.clear()
	for h in d["hp"]:
		_hp_by_wave.append(h)
