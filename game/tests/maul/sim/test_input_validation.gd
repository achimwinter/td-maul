extends "res://tests/test_case.gd"
## Eingabevalidierung (#42): Netz-Commands, Datenfloats, Division durch 0 bei fehlerhaften Daten.

func _good() -> Dictionary:
	CommandCatalog.register_all()
	return BuildCommand.make(1, 5, 2, "single", Vector2i(3, 4)).to_dict()

func test_from_dict_rejects_missing_keys() -> void:
	for key in ["t", "p", "k", "s", "i", "cx", "cy"]:
		var d := _good()
		d.erase(key)
		assert_eq(Command.from_dict(d), null, "ohne %s" % key)
	var u := SellCommand.make(0, 1, 0, Vector2i(3, 4)).to_dict()
	u.erase("cx")
	assert_eq(Command.from_dict(u), null)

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
	d["t"] = ["build"]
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
	var c := Command.from_dict(parsed) as BuildCommand
	assert_true(c != null)
	assert_eq(c.cell, Vector2i(3, 4))
	assert_eq(c.player_id, 1)
	assert_eq(c.tick, 5)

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

func test_zero_values_in_data_do_not_crash() -> void:
	var r: Dictionary = Registry.load_json("res://data/maul/rules.json")
	r["wave"]["spawn_gap_ticks"] = 0
	r["wave"]["boss_every"] = 0
	r["wave"]["build_ticks"] = 1
	r["wave"]["first_build_ticks"] = 1
	var rng := RngStreams.new(1)
	assert_eq(rng.between("x", 5, 3), 5)
	assert_eq(rng.range_int("x", 0), 0)
	var w := SimWorld.new(1)
	w.setup(r, Registry.load_dir("res://data/maul/shop"))
	w.run(300)   # kein Modulo/Division durch 0 im Director
	assert_true(w.tick == 300)
