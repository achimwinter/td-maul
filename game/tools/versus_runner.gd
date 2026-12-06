extends SceneTree
## Versus-Bot-Balancing (headless): Bots spielen ein komplettes Versus-Spiel gegeneinander (nur ueber Commands).
## Aufruf: godot --headless --path game -s tools/versus_runner.gd -- --seeds=10 --levels=easy,normal,hard
## Optionen:
##   --seeds=N         Spiele je Aufstellung (Standard 10), --seed-base=N (Standard 2000)
##   --levels=a,b,..   Stufe je Bot (Spieler 0..); eine Aufstellung = alle Bots dieser Liste spielen gegeneinander.
##                     Mehrere Aufstellungen mit ';' trennen, z.B. "easy,hard;normal,normal,normal"
##   --max-minutes=N   Sim-Zeit-Limit (Standard 60)
##   --set=a.b=v,..    rules-Werte (versus.* / wave.* / lives ...) ueberschreiben
##   --rotate=0|1      Sitzplaetze je Seed rotieren (Standard 1), gleicht Positionsvorteile aus
##   --md=PFAD         Markdown zusaetzlich in Datei schreiben

const SimLevels := ["easy", "normal", "hard"]

func _init() -> void:
	var opts := {"seeds": "10", "seed-base": "2000", "levels": "easy,normal,hard", "max-minutes": "60", "set": "", "rotate": "1", "md": ""}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1]
	var base_rules: Dictionary = VersusWorld.make_rules(Registry.load_json("res://data/maul/rules.json"), Registry.load_json("res://data/versus/rules.json"))
	var shop: Dictionary = Registry.load_dir("res://data/maul/shop")
	for kv in String(opts["set"]).split(",", false):
		var parts := kv.split("=")
		var path := parts[0].split(".")
		var node: Dictionary = base_rules
		for i in path.size() - 1:
			node = node[path[i]]
		if parts.size() != 2 or not node.has(path[-1]):
			printerr("--set %s ungueltig" % kv)
			quit(2)
			return
		node[path[-1]] = int(parts[1])
	var max_ticks := int(opts["max-minutes"]) * 1200
	var out := "### Versus-Bot-Lauf (%d Seeds, Limit %d Min)\n\n" % [int(opts["seeds"]), int(opts["max-minutes"])]
	out += "| Aufstellung | Sitz | Siege | Platz o. | Ausgeschieden in Welle (med) | Leben am Ende (med) | Spiel-Welle med | Spieldauer med (s) | Limit |\n|---|---|---|---|---|---|---|---|---|\n"
	for setup in String(opts["levels"]).split(";", false):
		var lv: Array = Array(setup.split(",", false))
		out += _run_setup(base_rules, shop, lv, int(opts["seeds"]), int(opts["seed-base"]), max_ticks, opts["rotate"] == "1")
	print(out)
	if opts["md"] != "":
		var f := FileAccess.open(opts["md"], FileAccess.WRITE)
		if f != null:
			f.store_string(out)
	quit(0)

static func _median(a: Array) -> int:
	if a.is_empty():
		return 0
	var b := a.duplicate()
	b.sort()
	return b[b.size() / 2]

## Spielt eine Aufstellung ueber mehrere Seeds; Stufen werden je Seed rotiert (Sitz -> Stufe), Auswertung je Stufe.
func _run_setup(base_rules: Dictionary, shop: Dictionary, lv: Array, n_seeds: int, base: int, max_ticks: int, rotate: bool) -> String:
	var n := lv.size()
	var per := {}   ## Stufe -> Array von Ergebniszeilen
	var games: Array = []
	for i in n_seeds:
		var assign: Array = []   ## Sitz -> Stufe
		for p in n:
			assign.append(lv[(p + (i if rotate else 0)) % n])
		games.append(_play(base_rules, shop, base + i, assign, max_ticks))
	var label := ",".join(lv)
	var names := []
	for l in lv:
		if not names.has(l):
			names.append(l)
	var out := ""
	var game_waves := games.map(func(g): return g["wave"])
	var game_secs := games.map(func(g): return g["ticks"] / 20)
	var capped := games.filter(func(g): return g["capped"]).size()
	for l in names:
		var rows: Array = []
		for g in games:
			for p in n:
				if g["assign"][p] == l:
					rows.append({"place": g["places"][p], "elim": g["elim_wave"][p], "lives": g["lives"][p]})
		var wins := rows.filter(func(r): return r["place"] == 1).size()
		var elim := rows.filter(func(r): return r["elim"] > 0).map(func(r): return r["elim"])
		var places := rows.map(func(r): return r["place"])
		var psum := 0
		for x in places:
			psum += x
		out += "| %s | %s | %d/%d | %.2f | %s | %d | %d | %d | %d |\n" % [label, l, wins, rows.size(), float(psum) / maxi(rows.size(), 1),
			str(_median(elim)) if not elim.is_empty() else "-", _median(rows.map(func(r): return r["lives"])), _median(game_waves), _median(game_secs), capped]
	return out

func _play(base_rules: Dictionary, shop: Dictionary, seed_value: int, assign: Array, max_ticks: int) -> Dictionary:
	var n := assign.size()
	var w := VersusWorld.new(seed_value)
	var rules: Dictionary = base_rules.duplicate(true)
	rules["players"] = n
	if not w.setup(rules, shop):
		printerr("setup: " + w.data_err)
		quit(2)
		return {}
	var ids: Array = range(n)
	w.set_bots(ids)
	for p in n:
		w.set_bot_level(p, assign[p])
	var elim_wave := []
	elim_wave.resize(n)
	elim_wave.fill(0)
	while w.tick < max_ticks and not w.is_over():
		w.step()
		for ev in w.events:
			if ev["type"] == "player_eliminated":
				elim_wave[int(ev["player"])] = w.wave_global
	var rank := w.ranking()
	var places := []
	places.resize(n)
	for i in rank.size():
		places[rank[i]] = i + 1
	var lives := []
	for p in n:
		lives.append(w.board_of(p).lives)
	return {"assign": assign, "places": places, "elim_wave": elim_wave, "lives": lives, "wave": w.wave_global, "ticks": w.tick, "capped": not w.is_over()}
