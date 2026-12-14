extends "res://tests/test_case.gd"
## Modus-Abstraktion (ADR-0019, Review #21/#22): LevelRunner und Netzschicht kennen nur GameMode/SimBase/Command.
## Ein Dummy-Modus ohne eine einzige Maul-Klasse muss laufen; fremde Command-Typen fallen im Wire-Pfad durch.

class DummyCmd extends Command:
	func type_name() -> String:
		return "dummy_noop"

class DummySim extends SimBase:
	var rules_seen := {}
	func setup(p_rules: Dictionary, _p_shop: Dictionary = {}) -> bool:
		rules_seen = p_rules
		return true
	func step() -> void:
		events.clear()
		fired.clear()
		events.append({"type": "dummy_rejected", "player": 0, "reason": "phase", "cell": Vector2i(3, 4)})
		tick += 1
	func submit(_c: Command) -> bool:
		return true

class DummyMode extends GameMode:
	func _init() -> void:
		id = "dummy"
		data_dir = "res://data/maul"   # nur zum Laden irgendwelcher gueltiger Daten
	func command_catalog() -> Array[GDScript]:
		return [DummyCmd]
	func create_world(_seed_value: int) -> SimBase:
		return DummySim.new()
	func rejection_of(ev: Dictionary, local_player: int) -> Dictionary:
		if ev["type"] == "dummy_rejected" and ev["player"] == local_player:
			return {"reason": ev["reason"], "cell": ev["cell"]}
		return {}

func test_runner_ticks_dummy_mode_and_forwards_rejections() -> void:
	var r := LevelRunner.new()
	r.mode = DummyMode.new()
	assert_true(r.start(5))
	assert_true(r.sim is DummySim)
	var got := []
	r.build_rejected.connect(func(reason: String, cell: Vector2i): got.append([reason, cell]))
	for i in 3:
		r._process(LevelRunner.TICK_DT)
	assert_eq(r.sim.tick, 3)
	assert_eq(got.size(), 3)
	assert_eq(got[0], ["phase", Vector2i(3, 4)])
	assert_eq(r.events.size(), 3)

func test_runner_reloads_data_when_mode_changes() -> void:
	var r := LevelRunner.new()
	r.mode = DummyMode.new()
	assert_true(r.start(1))
	r.mode = ModeRegistry.default_mode()
	assert_true(r.start(1))
	assert_true(r.sim is SimWorld, "Regeln des neuen Modus geladen")

func test_wire_rejects_foreign_command_types() -> void:
	# Registry des Dummy-Modus aktiv: Maul-Typen duerfen weder valid noch dekodierbar sein (Review #21).
	DummyMode.new().register_commands()
	var maul := [{"t": "build", "s": 1, "i": "stone", "cx": 3, "cy": 4}, {"t": "ready", "s": 2, "v": 1}]
	assert_eq(Wire.decode_commands(maul, 1, 5).size(), 0, "fremde Typen verworfen")
	assert_true(not Wire.valid_command(maul[0]), "valid_command: fremder Typ")
	assert_eq(Wire.decode_commands([{"t": "dummy_noop", "s": 1}], 1, 5).size(), 1)
	# und umgekehrt: nach dem Maul-Modus ist der Dummy-Typ unbekannt
	ModeRegistry.default_mode().register_commands()
	assert_eq(Wire.decode_commands([{"t": "dummy_noop", "s": 1}], 1, 5).size(), 0)
	assert_eq(Wire.decode_commands([{"t": "build", "s": 1, "i": "stone", "cx": 3, "cy": 4}], 1, 5).size(), 1)

func test_net_and_sim_do_not_know_other_layers() -> void:
	## Abhaengigkeitslint (ADR-0019, Review #24g): net/ kennt keine Modus-Klassen, sim_* nicht modes/ und nicht net/.
	var maul_names := ["SimWorld", "CommandCatalog", "BuildCommand", "SellCommand", "ReadyCommand", "Pathing", "WorldView", "Hud"]
	for f in _gd("res://scripts/net"):
		var t := _code(f)
		for n in maul_names:
			assert_true(not _has_word(t, n), "%s kennt %s (net/ nur SimBase/Command)" % [f.get_file(), n])
		assert_true(not t.contains("res://data/maul"), "%s: hartkodierter Modus-Datenpfad" % f.get_file())
	for dir in ["res://scripts/sim_maul", "res://scripts/sim_versus", "res://scripts/sim_hero", "res://scripts/sim"]:
		for f in _gd(dir):
			var t := _code(f)
			for n in ["ModeRegistry", "GameMode", "LockstepSession", "LevelRunner"]:
				assert_true(not _has_word(t, n), "%s kennt %s (sim_* kennt weder modes/ noch net/)" % [f.get_file(), n])

func _gd(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(dir_path)
	if d == null:
		return out
	for n in d.get_directories():
		out.append_array(_gd(dir_path.path_join(n)))
	for n in d.get_files():
		if n.ends_with(".gd"):
			out.append(dir_path.path_join(n))
	return out

## Quelltext ohne Kommentare (Hinweise im Kommentar duerfen Namen nennen).
func _code(path: String) -> String:
	var lines: Array[String] = []
	for l in FileAccess.get_file_as_string(path).split("\n"):
		var i := l.find("#")
		lines.append(l if i < 0 else l.substr(0, i))
	return "\n".join(lines)

func _has_word(text: String, word: String) -> bool:
	return RegEx.create_from_string("\\b" + word + "\\b").search(text) != null

func test_build_world_without_mode_is_null() -> void:
	var info := {"seed": 1, "rules": {}, "shop": {}, "players": [0]}
	assert_true(LockstepSession.build_world(info) == null, "fehlender Modus => keine Welt")
	info["mode"] = "gibtsnicht"
	assert_true(LockstepSession.build_world(info) == null)
	var m := ModeRegistry.default_mode()
	info["mode"] = "anderer"
	assert_true(LockstepSession.build_world(info, m) == null, "Modus passt nicht zur Start-Info")
