extends SceneTree
## Headless-Runner: `godot --headless --path game -s tests/run_tests.gd`
## Findet tests/test_*.gd (auch in Unterordnern), führt alle `test_*`-Methoden aus.
## Exit-Code 1 bei Fehlern.
## `-- --mode=rogue|maul|all` (Standard all): Suites aus tests/rogue bzw. tests/maul nur fuer den Modus;
## tests/core, tests/net, tests/common und die Wurzel laufen immer.

func _init() -> void:
	var files: Array[String] = []
	var mode := "all"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="):
			mode = a.substr(7)
	if not mode in ["all", "rogue", "maul"]:
		print("Unbekannter --mode: %s (rogue|maul|all)" % mode)
		quit(2)
		return
	_collect("res://tests", files)
	files = files.filter(func(f: String): return _in_mode(f, mode))
	files.sort()
	var total := 0
	var failed := 0
	for path in files:
		var script: GDScript = load(path)
		if script == null or not script.can_instantiate():
			print("  FAIL %s (Skript lädt nicht)" % path.trim_prefix("res://tests/"))
			total += 1
			failed += 1
			continue
		var inst = script.new()
		# Command-Registry wie im Spiel: genau die Typen des Modus (Verzeichnis), sonst Standardmodus.
		var reg_mode := "rogue" if path.begins_with("res://tests/rogue/") else ("hero_lines" if path.begins_with("res://tests/hero/") else ModeRegistry.DEFAULT_ID)
		var methods: Array[String] = []
		for m in inst.get_method_list():
			if String(m.name).begins_with("test_"):
				methods.append(m.name)
		methods.sort()
		for name in methods:
			inst.failures.clear()
			ModeRegistry.get_mode(reg_mode).register_commands()
			inst.call(name)
			total += 1
			if inst.failures.is_empty():
				print("  ok   %s::%s" % [path.trim_prefix("res://tests/"), name])
			else:
				failed += 1
				print("  FAIL %s::%s" % [path.trim_prefix("res://tests/"), name])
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

## Modus-Suites nur bei passendem --mode; alles andere (core/net/common/Wurzel) immer.
func _in_mode(path: String, mode: String) -> bool:
	if mode == "all":
		return true
	if path.begins_with("res://tests/versus/") or path.begins_with("res://tests/hero/"):   # Versus baut auf der Maul-Sim, Hero ist klein: laufen mit dem Maul-Job
		return mode == "maul"
	for m in ["rogue", "maul"]:
		if path.begins_with("res://tests/%s/" % m):
			return m == mode
	return true
