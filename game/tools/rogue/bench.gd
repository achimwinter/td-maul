extends SceneTree
## Tick-Benchmark: 300 Türme, Welle ~30, viele Gegner. Aufruf:
##   godot --headless --path game -s tools/bench.gd [-- --ticks=600]
## Gibt Mikrosekunden pro Tick aus. Nur Messwerkzeug (kein CI-Gate, vgl. tests/bench/).

func _init() -> void:
	var ticks := 600
	var interval := 100
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ticks="):
			ticks = int(a.substr(8))
		if a.begins_with("--interval="):
			interval = int(a.substr(11))
	var r := RogueBench.run(7, 300, 30, ticks, interval)
	print("enemies=%d towers=%d wave=%d ticks=%d  avg=%.0f us/tick  max=%.0f us" % [r["enemies"], r["towers"], r["wave"], ticks, r["avg_us"], r["max_us"]])
	quit(0)
