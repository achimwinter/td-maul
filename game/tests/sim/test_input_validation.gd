extends "res://tests/test_case.gd"
## Eingabevalidierung (#42): Netz-Commands, Datenfloats, Division durch 0 bei fehlerhaften Daten.

func _good() -> Dictionary:
	CommandCatalog.register_all()
	return BuyCommand.make(1, 5, 2, "single", Vector2i(3, 4)).to_dict()

func test_from_dict_rejects_missing_keys() -> void:
	for key in ["t", "p", "k", "s", "i", "cx", "cy"]:
		var d := _good()
		d.erase(key)
		assert_eq(Command.from_dict(d), null, "ohne %s" % key)
	var u := UpgradeCommand.make(0, 1, 0, 3, "power").to_dict()
	u.erase("b")
	assert_eq(Command.from_dict(u), null)
	var l := ChooseLevelUpCommand.make(0, 1, 0, 1).to_dict()
	l.erase("ix")
	assert_eq(Command.from_dict(l), null)

func test_from_dict_rejects_wrong_types() -> void:
	var d := _good()
	d["i"] = 42
	assert_eq(Command.from_dict(d), null)
	d = _good()
	d["cx"] = "7"
	assert_eq(Command.from_dict(d), null)
	d = _good()
	d["p"] = 1.5
	assert_eq(Command.from_dict(d), null)
	d = _good()
	d["k"] = null
	assert_eq(Command.from_dict(d), null)
	d = _good()
	d["t"] = ["buy"]
	assert_eq(Command.from_dict(d), null)
	d = _good()
	d["t"] = "gibt_es_nicht"
	assert_eq(Command.from_dict(d), null)
	d = _good()
	d["cx"] = 1 << 50
	assert_eq(Command.from_dict(d), null)
	d = _good()
	d["i"] = "x".repeat(500)
	assert_eq(Command.from_dict(d), null)

func test_from_dict_accepts_json_floats() -> void:
	var wire := JSON.stringify(_good())
	var parsed: Dictionary = JSON.parse_string(wire)   # Zahlen kommen als float
	var c := Command.from_dict(parsed) as BuyCommand
	assert_true(c != null)
	assert_eq(c.cell, Vector2i(3, 4))
	assert_eq(c.player_id, 1)
	assert_eq(c.tick, 5)

func test_from_wire_checks_ranges() -> void:
	var d := _good()
	assert_true(Command.from_wire(d, 2, 0, 100) != null)
	assert_eq(Command.from_wire(d, 1, 0, 100), null, "player_id 1 bei max_players 1")
	assert_eq(Command.from_wire(d, 2, 10, 100), null, "Tick vor dem Fenster")
	assert_eq(Command.from_wire(d, 2, 0, 3), null, "Tick nach dem Fenster")
	d["s"] = -1
	assert_eq(Command.from_wire(d, 2, 0, 100), null)

func test_registry_rejects_non_integer_numbers() -> void:
	assert_eq(Registry.find_non_int({"a": 1, "b": [1, 2.0]}), "")
	assert_eq(Registry.find_non_int({"a": {"b": [1, 2.5]}}), "a.b[1]")
	assert_eq(Registry.find_non_int({"a": INF}), "a")
	var f := FileAccess.open("user://test_float.json", FileAccess.WRITE)
	f.store_string('{"id": "x", "wave": {"hp_growth_permille": 1150.5}}')
	f.close()
	assert_eq(Registry.load_json("user://test_float.json"), null)
	f = FileAccess.open("user://test_int.json", FileAccess.WRITE)
	f.store_string('{"id": "x", "n": 3.0}')
	f.close()
	var ok = Registry.load_json("user://test_int.json")
	assert_true(ok is Dictionary and typeof(ok["n"]) == TYPE_INT)

func test_zero_divisors_in_data_do_not_crash() -> void:
	var r: Dictionary = Registry.load_json("res://data/rules.json")
	r["wave"]["extra_every_waves"] = 0
	r["wave"]["interval_ticks"] = 0
	var d := WaveDirector.new(r["wave"])
	assert_eq(d.enemies_for_wave(7), r["wave"]["enemies_base"])
	var rng := RngStreams.new(1)
	assert_eq(rng.between("x", 5, 3), 5)
	assert_eq(rng.range_int("x", 0), 0)
	var w := SimWorld.new(1)
	r["map"]["width"] = 40
	r["map"]["height"] = 40
	r["map"]["margin"] = 6
	w.setup(r, Registry.load_dir("res://data/shop"))
	w.run(30)   # kein Modulo 0 im Director
	assert_true(w.tick == 30)
