class_name Bench
extends RefCounted
## Benchmark-Szenario (nur Werkzeug/Tests, nicht Teil der Sim): Maze mit `tower_count` Tuermen und
## `enemy_count` unsterblichen Gegnern auf dem Feld (nachgespawnt).

## Liefert {avg_us, max_us, enemies, towers, rebuilds}. Misst `ticks` Ticks.
static func run(seed_value: int, tower_count: int, enemy_count: int, ticks: int, base_rules: Dictionary = {}) -> Dictionary:
	var rules: Dictionary = base_rules if not base_rules.is_empty() else Registry.load_json("res://data/maul/rules.json")
	rules["wave"]["first_build_ticks"] = 100000000   # keine Welle: Gegner kommen aus dem Szenario
	rules["lives"] = 1000000000
	rules["start_gold"] = 1000000000
	var shop := Registry.load_dir("res://data/maul/shop")
	var w := SimWorld.new(seed_value)
	w.setup(rules, shop)
	# Maze: Tuerme im Raster-Muster (jede zweite Kachel in jeder zweiten Zeile), solange ein Weg bleibt
	var n_towers := 0
	for y in range(6, w.map.height - 6, 2):
		for x in range(6, w.map.width - 6, 2):
			if n_towers < tower_count and w.try_build(0, "single" if n_towers % 3 != 0 else "area", Vector2i(x, y)) == "":
				n_towers += 1
	for i in enemy_count:   # Gegner nacheinander spawnen => ueber den Weg verteilt
		w.spawn_enemy(i % 4, 1000000000)
		w.run(10)
	var total := 0
	var worst := 0
	for i in ticks:
		if i % 10 == 0:
			w.spawn_enemy(0, 1000000000)   # Nachschub haelt die Last hoch
		var t0 := Time.get_ticks_usec()
		w.step()
		var dt := Time.get_ticks_usec() - t0
		total += dt
		worst = maxi(worst, dt)
	return {"avg_us": float(total) / ticks, "max_us": float(worst), "enemies": w.enemy_count(), "towers": n_towers,
		"rebuilds": w.map.fields_version}
