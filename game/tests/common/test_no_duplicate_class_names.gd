extends "res://tests/test_case.gd"
## Godot erlaubt jeden globalen class_name nur einmal und meldet Duplikate erst beim Import (ADR-0019).
## Rogue-Klassen tragen das Praefix `Rogue`; dieser Test faengt jede neue Kollision ab.

func _gd(dir_path: String, out: Array[String]) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for n in d.get_directories():
		if not n.begins_with("."):
			_gd(dir_path.path_join(n), out)
	for n in d.get_files():
		if n.ends_with(".gd"):
			out.append(dir_path.path_join(n))

func test_no_duplicate_class_names() -> void:
	var files: Array[String] = []
	for root in ["res://scripts", "res://tests", "res://tools"]:
		_gd(root, files)
	var re := RegEx.create_from_string("(?m)^class_name\\s+(\\w+)")
	var seen := {}
	for f in files:
		var m := re.search(FileAccess.get_file_as_string(f))
		if m == null:
			continue
		var n := m.get_string(1)
		assert_true(not seen.has(n), "class_name %s doppelt: %s und %s" % [n, seen.get(n, ""), f])
		seen[n] = f
	assert_true(seen.size() > 80, "zu wenige class_name gefunden: %d" % seen.size())

func test_rogue_classes_are_prefixed() -> void:
	## Dateien in sim_rogue/view_rogue/ui_rogue/tools/rogue tragen nur Rogue*-Klassen.
	var files: Array[String] = []
	for root in ["res://scripts/sim_rogue", "res://scripts/view_rogue", "res://scripts/ui_rogue", "res://tools/rogue"]:
		_gd(root, files)
	var re := RegEx.create_from_string("(?m)^class_name\\s+(\\w+)")
	for f in files:
		var m := re.search(FileAccess.get_file_as_string(f))
		if m != null:
			assert_true(m.get_string(1).begins_with("Rogue"), "%s: class_name ohne Rogue-Praefix" % f)
