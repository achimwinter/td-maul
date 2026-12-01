extends SceneTree
## Tick-Benchmark: 200 Türme (Maze), 150+ Gegner. Aufruf:
##   godot --headless --path game -s tools/bench.gd [-- --ticks=600]
## Gibt Mikrosekunden pro Tick aus. Nur Messwerkzeug (kein CI-Gate, vgl. tests/bench/).

func _init() -> void:
	var ticks := 600
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ticks="):
			ticks = int(a.substr(8))
	var r := Bench.run(7, 200, 150, ticks)
	print("enemies=%d towers=%d ticks=%d  avg=%.0f us/tick  max=%.0f us" % [r["enemies"], r["towers"], ticks, r["avg_us"], r["max_us"]])
	quit(0)
