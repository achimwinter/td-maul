extends SceneTree
## Kartengenerierung messen: `godot --headless --path game -s tools/bench_map.gd [-- --seeds=40 --size=100]`

func _init() -> void:
	var seeds := 40
	var size := 100
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			seeds = int(a.substr(8))
		if a.begins_with("--size="):
			size = int(a.substr(7))
	var times: Array[int] = []
	for s in seeds:
		var t0 := Time.get_ticks_msec()
		var m := RogueMapDef.generate(RngStreams.new(s), size, size, 4, 12)
		times.append(Time.get_ticks_msec() - t0)
		if "--verbose" in OS.get_cmdline_user_args():
			print("seed %d: %d ms, %d Versuche" % [s, times[-1], RogueMapGen.last_attempts])
		if m == null or m.roads.size() != 4:
			print("seed %d: FEHLSCHLAG" % s)
	times.sort()
	print("size=%d seeds=%d  median=%d ms  p90=%d ms  max=%d ms  attempts(last)=%d" % [size, seeds, times[times.size() / 2], times[times.size() * 9 / 10], times[-1], RogueMapGen.last_attempts])
	quit(0)
