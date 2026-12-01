class_name PerfProbe
extends Node
## Entwickler-Messwerkzeug (nur Web-DEBUG-Export, `?nettest=perf&towers=120&enemies=150&secs=8&reduce=0`):
## baut ein Last-Szenario (Maze mit vielen Tuermen, viele Gegner inkl. Flieger) in das echte Spiel und misst
## in Phasen Frame-Zeit, Sim-Zeit je Frame (LevelRunner.step_usec), Zeichenzeit (pre/post_draw), Draw-Calls und Nodes.
## Phasen trennen die Kosten: voll / ohne Welt-Ansicht / ohne HUD / ohne Sim (Pause). Ergebnis in window.__result.
## Nur Messung, nie Teil der Sim; nutzt nur oeffentliche Sim-API wie tools/bench_scenario.gd.

var runner: LevelRunner
var ctl: ModeController
var _secs := 8.0
var _towers := 120
var _enemies := 150
var _phases := [["voll", true, true, 1], ["ohne_ansicht", false, true, 1], ["ohne_hud", true, false, 1], ["pause", true, true, 0]]
var _pi := -1
var _t_phase := 0.0
var _frames: PackedFloat64Array = []
var _steps: PackedFloat64Array = []
var _draws: PackedFloat64Array = []
var _calls: PackedFloat64Array = []
var _draw_t0 := 0
var _result := {}
var _last_us := 0
var _stall_ms := 0.0   ## Audio-Modus: kuenstliche Hauptthread-Last je Frame (busy-wait)
var _audio_mode := false
var _music_bus := -1
var _spam := false   ## Dauer-SFX: jeden Frame alle Welt-Sounds anfordern (Audio-Limits/Budget greifen wie im Spiel)
var _lvl_sec := -1
var _lvl_max := -200.0
var _lvl: Array = []    ## je volle Sekunde der Phase: Spitzenpegel (dB) des Musik-Busses (ohne SFX)

static func param(key: String, def: String) -> String:
	var q = JavaScriptBridge.eval("new URLSearchParams(location.search).get('%s') || ''" % key)
	return str(q) if str(q) != "" else def

static func rules_override() -> Dictionary:
	var r: Dictionary = Registry.load_json("res://data/maul/rules.json")
	var wave: Dictionary = r["wave"].duplicate(true)
	wave["first_build_ticks"] = 100000000   # keine Welle: Gegner kommen aus dem Szenario
	return {"wave": wave, "lives": 1000000000, "start_gold": 1000000000}

func start(p_runner: LevelRunner, p_ctl: ModeController) -> void:
	runner = p_runner
	ctl = p_ctl
	_secs = float(param("secs", "8"))
	_spam = param("spam", "0") == "1"
	_music_bus = AudioServer.get_bus_index("Music")
	var only := param("only", "")
	if only != "":
		_phases = _phases.filter(func(p): return p[0] == only)
	_audio_mode = param("audio", "0") == "1"
	if _audio_mode:   # Phasen = Hauptthread-Last (?stalls=0,10,..., Standard 0/10/20/40 ms) je Frame (Ansicht/HUD aus, Pause): isoliert die Audio-Pipeline
		_phases = []
		for st in param("stalls", "0,10,20,40").split(","):
			_phases.append(["stall_" + st, false, false, 0])
	_towers = int(param("towers", "120"))
	_enemies = int(param("enemies", "150"))
	if param("reduce", "0") == "1":
		Settings.set_value("reduce_effects", true, false)
	var w := runner.sim as SimWorld
	var n := 0
	for pass_i in 2:   # erst Schachbrett (Maze), dann die uebrigen Kacheln, solange ein Weg bleibt
		for y in range(3, w.map.height - 3):
			for x in range(3, w.map.width - 3):
				if n < _towers and (x + y) % 2 == pass_i and w.try_build(0, "single" if n % 3 != 0 else "area", Vector2i(x, y)) == "":
					n += 1
	for i in _enemies:
		w.spawn_enemy(5 if i % 6 == 0 else i % 4, 1000000000)   # jeder sechste ein Flieger ("air")
		w.run(10)
	_result = {"towers": n, "enemies": w.enemy_count(), "reduce": Settings.get_value("reduce_effects")}
	RenderingServer.frame_pre_draw.connect(func(): _draw_t0 = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func(): _draws.append(float(Time.get_ticks_usec() - _draw_t0) / 1000.0))
	_next_phase()

func _next_phase() -> void:
	_pi += 1
	if _pi >= _phases.size():
		JavaScriptBridge.eval("window.__mark && window.__mark('end')")
		set_process(false)
		JavaScriptBridge.eval("window.__result = %s" % JSON.stringify(_result))
		return
	var ph: Array = _phases[_pi]
	var cv = ctl.get("view")
	if cv != null:
		cv.visible = ph[1]
		var hide := param("hide", "")   # Diagnose: ?hide=terrain|fx|particles blendet Teile der Ansicht aus
		if hide != "":
			cv.get("_" + hide).visible = false
	var hud = ctl.get("hud")
	if hud != null:
		hud.visible = ph[2]
	runner.speed = ph[3]
	if _audio_mode:
		_stall_ms = float(String(ph[0]).substr(6))
	JavaScriptBridge.eval("window.__mark && window.__mark('%s')" % ph[0])
	_lvl.clear()
	_lvl_sec = -1
	_t_phase = -1.0   # erste Sekunde einschwingen (Aufwaermen)
	_frames.clear()
	_steps.clear()
	_draws.clear()
	_calls.clear()
	_last_us = Time.get_ticks_usec()

func _process(_d: float) -> void:
	if _stall_ms > 0.0:
		var t_end := Time.get_ticks_usec() + int(_stall_ms * 1000.0)
		while Time.get_ticks_usec() < t_end:
			pass
	if _spam:
		for snd in ["shot_single", "shot_area", "hit", "enemy_die", "place"]:
			Audio.play(snd)
	var now := Time.get_ticks_usec()
	var dt := float(now - _last_us) / 1000.0
	_last_us = now
	_t_phase += dt / 1000.0
	if _t_phase < 0.0:
		_draws.clear()
		return
	var sec := int(_t_phase)
	var pk := maxf(AudioServer.get_bus_peak_volume_left_db(_music_bus, 0), AudioServer.get_bus_peak_volume_right_db(_music_bus, 0))
	if sec != _lvl_sec:
		if _lvl_sec >= 0:
			_lvl.append(snappedf(_lvl_max, 0.1))
		_lvl_sec = sec
		_lvl_max = -200.0
	_lvl_max = maxf(_lvl_max, pk)
	_frames.append(dt)
	_steps.append(float(runner.step_usec) / 1000.0)
	_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if _t_phase >= _secs:
		var ph: Array = _phases[_pi]
		var s := _frames.duplicate()
		s.sort()
		_result[ph[0]] = {
			"frames": s.size(), "frame_ms_avg": snappedf(_avg(_frames), 0.01), "frame_ms_p95": snappedf(s[int(s.size() * 0.95)], 0.01),
			"frame_ms_max": snappedf(s[s.size() - 1], 0.01), "sim_ms_avg": snappedf(_avg(_steps), 0.01),
			"draw_ms_avg": snappedf(_avg(_draws), 0.01), "draw_calls": int(_avg(_calls)),
			"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			"music_db_by_s": _lvl.duplicate(),
			"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
		}
		_next_phase()

static func _avg(a: PackedFloat64Array) -> float:
	if a.is_empty():
		return 0.0
	var t := 0.0
	for v in a:
		t += v
	return t / a.size()
