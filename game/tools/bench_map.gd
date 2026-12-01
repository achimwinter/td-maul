extends SceneTree
## Wegsuche messen: `godot --headless --path game -s tools/bench_map.gd [-- --builds=200]`
## Misst die Zeit eines Bau-Versuchs (4 Flowfield-BFS + Pruefung) und einer Neuberechnung (Verkauf).

func _init() -> void:
	var builds := 200
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--builds="):
			builds = int(a.substr(9))
	var rules: Dictionary = Registry.load_json("res://data/maul/rules.json")
	rules["start_gold"] = 1000000000
	var w := SimWorld.new(1)
	w.setup(rules, Registry.load_dir("res://data/maul/shop"))
	var times: Array[int] = []
	var rng := RngStreams.new(5)
	var ok := 0
	for i in builds:
		var c := Vector2i(rng.range_int("b", w.map.width), rng.range_int("b", w.map.height))
		var t0 := Time.get_ticks_usec()
		if w.try_build(0, "single", c) == "":
			ok += 1
		times.append(Time.get_ticks_usec() - t0)
	times.sort()
	print("Bau-Versuche=%d gebaut=%d  median=%d us  p90=%d us  max=%d us  Weglaenge=%d" % [builds, ok, times[times.size() / 2], times[times.size() * 9 / 10], times[-1], w.map.path_length()])
	quit(0)
