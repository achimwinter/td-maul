extends SceneTree
## Headless-Runner: `godot --headless --path game -s tests/run_tests.gd`
## Findet tests/test_*.gd (auch in Unterordnern), führt alle `test_*`-Methoden aus.
## Exit-Code 1 bei Fehlern.

func _init() -> void:
	var files: Array[String] = []
	_collect("res://tests", files)
	files.sort()
	var total := 0
	var failed := 0
	for path in files:
		var script: GDScript = load(path)
		if script == null or not script.can_instantiate():
			print("  FAIL %s (Skript lädt nicht)" % path.get_file())
			total += 1
			failed += 1
			continue
		var inst = script.new()
		var methods: Array[String] = []
		for m in inst.get_method_list():
			if String(m.name).begins_with("test_"):
				methods.append(m.name)
		methods.sort()
		for name in methods:
			inst.failures.clear()
			inst.call(name)
			total += 1
			if inst.failures.is_empty():
				print("  ok   %s::%s" % [path.get_file(), name])
			else:
				failed += 1
				print("  FAIL %s::%s" % [path.get_file(), name])
				for f in inst.failures:
					print("       - %s" % f)
	print("\n%d Tests, %d fehlgeschlagen" % [total, failed])
	quit(1 if failed > 0 else 0)

func _collect(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd":
			out.append(dir_path.path_join(f))
	for d in dir.get_directories():
		_collect(dir_path.path_join(d), out)
