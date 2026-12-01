extends SceneTree
## Tabelle der Upgrade-Effizienz je Fraktionsturm: `godot --headless --path game -s tools/upgrade_report.gd [-- --md=datei]`.
## Spalten: Stufe/Pfad, Kosten (Upgrade), gezahlt gesamt, Effektwert, EW-Gewinn je Upgrade-Gold relativ zum Neukauf (Stufe 1),
## EW je Gesamtgold relativ zum Neukauf, Zielart.

func _init() -> void:
	var shop := {}
	for f in DirAccess.get_files_at("res://data/maul/shop"):
		if f.ends_with(".json"):
			var d: Dictionary = Registry.load_json("res://data/maul/shop/" + f)
			shop[d["id"]] = d
	var types := {}
	for id in shop:
		types[shop[id]["type"]] = true
	var keys := types.keys()
	keys.sort()
	var lines: PackedStringArray = ["| Typ | Pfad | Stufe | Name | Upgrade-Gold | Gesamt-Gold | EW | EW-Gewinn/Gold (rel. Neukauf) | EW/Gesamt-Gold (rel.) | Ziele |", "|---|---|---|---|---|---|---|---|---|---|"]
	for tk in keys:
		if tk == "stone":
			continue
		var ch := TowerValue.chains(shop, tk)
		for p in ch:
			var chain: Array = ch[p]
			var ref: float = TowerValue.effect_value(chain[0]) / float(chain[0]["cost"])
			var paid := 0
			var prev := 0.0
			for i in chain.size():
				var d: Dictionary = chain[i]
				var ew := TowerValue.effect_value(d)
				paid += int(d["cost"])
				var marg := ((ew - prev) / float(d["cost"]) / ref) if i > 0 else 1.0
				var cum := ew / float(paid) / ref
				lines.append("| %s | %s | %d | %s | %d | %d | %.1f | %.2f | %.2f | %s |" % [tk, p, d["tier"], d["name"], d["cost"], paid, ew, marg, cum, d.get("targets", "ground")])
				prev = ew
	var md := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--md="):
			md = a.substr(5)
	if md != "":
		FileAccess.open(md, FileAccess.WRITE).store_string("\n".join(lines) + "\n")
	else:
		print("\n".join(lines))
	quit()
