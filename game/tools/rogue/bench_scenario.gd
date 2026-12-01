class_name RogueBench
extends RefCounted
## Benchmark-Szenario (nur Werkzeug/Tests, nicht Teil der Sim): viele Türme, Welle ~`target_wave`.

## Liefert {avg_us, max_us, enemies, towers, wave}. Misst `ticks` Ticks, nachdem Welle `target_wave` erreicht ist.
static func run(seed_value: int, tower_count: int, target_wave: int, ticks: int, interval := 100) -> Dictionary:
	var rules: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	rules["wave"]["first_tick"] = 20
	rules["wave"]["interval_ticks"] = interval   # schnelle Wellenfolge => Welle 30 nach ~3000 Ticks
	rules["wave"]["hp0"] = 1000000000       # Gegner überleben (Last bleibt hoch)
	rules["base_hp"] = 1000000000
	var shop := Registry.load_dir("res://data/rogue/shop")
	var w := RogueSimWorld.new(seed_value)
	w.setup(rules, shop)
	# Bauplätze entlang der Straßen (Kacheln neben der Straße, deterministisch geordnet)
	var seen := {}
	var cells: Array[Vector2i] = []
	for road in w.map.roads:
		for c in road:
			for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				if not seen.has(n) and w.can_build_at(n):
					seen[n] = true
					cells.append(n)
	var n_towers := mini(tower_count, cells.size())
	for i in n_towers:
		w.place_building(shop["single"] if i % 3 != 0 else shop["area"], cells[i], 0)
	while w.wave_number() < target_wave:
		w.step()
	var total := 0
	var worst := 0
	for i in ticks:
		var t0 := Time.get_ticks_usec()
		w.step()
		var dt := Time.get_ticks_usec() - t0
		total += dt
		worst = maxi(worst, dt)
	return {"avg_us": float(total) / ticks, "max_us": float(worst), "enemies": w.enemy_count(), "towers": n_towers, "wave": w.wave_number()}
