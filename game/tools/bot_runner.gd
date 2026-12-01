extends SceneTree
## Bot-Balancing-Harness (headless). Bots spielen NUR ueber Commands (tools/bot.gd).
## Aufruf: godot --headless --path game -s tools/bot_runner.gd -- --seeds=20 --strategy=maze
## Optionen:
##   --seeds=N            Anzahl Seeds je Strategie (Standard 10)
##   --seed-base=N        erster Seed (Standard 1000)
##   --strategy=a,b|all   Strategien (Standard all)
##   --max-minutes=N      Sim-Zeit-Limit je Spiel (Standard 40)
##   --csv=PFAD           Einzelspiele als CSV schreiben
##   --md=PFAD            Markdown-Auswertung zusaetzlich in Datei schreiben
##   --bot=k=v,...        Bot-Parameter ueberschreiben (row_gap, first_row, gap_width)
##   --set=a.b=v,c.d=v    rules.json-Werte fuer Szenarien ueberschreiben (nur Laufzeit, Daten bleiben unveraendert);
##                        Turmwerte: <turm>.<feld>=N; unbekannte Schluessel => Fehler (Exit 2)
##   --verbose            jedes Spiel einzeln ausgeben

const BotScript := preload("res://tools/bot.gd")

func _init() -> void:
	var opts := {"seeds": "10", "seed-base": "1000", "strategy": "all", "max-minutes": "40", "csv": "", "md": "", "set": "", "bot": ""}
	var verbose := false
	for a in OS.get_cmdline_user_args():
		if a == "--verbose":
			verbose = true
		elif a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1]
	var rules: Dictionary = Registry.load_json("res://data/maul/rules.json")
	var shop: Dictionary = Registry.load_dir("res://data/maul/shop")
	for kv in String(opts["set"]).split(",", false):
		var err := _apply_set(rules, shop, kv)
		if err != "":
			printerr("--set %s: %s" % [kv, err])
			quit(2)
			return
	var names: Array = Array(BotScript.STRATEGIES.keys()) if opts["strategy"] == "all" else Array(String(opts["strategy"]).split(","))
	var n_seeds := int(opts["seeds"])
	var base := int(opts["seed-base"])
	var max_ticks := int(opts["max-minutes"]) * 60 * SimWorld.TICKS_PER_SECOND
	var rows: Array = []
	var overrides := {}
	for kv in String(opts["bot"]).split(",", false):
		var parts := kv.split("=")
		overrides[parts[0]] = int(parts[1])
	for s in names:
		if not BotScript.STRATEGIES.has(s):
			printerr("Unbekannte Strategie: %s" % s)
			quit(2)
			return
		for i in n_seeds:
			var r: Dictionary = BotScript.play(rules.duplicate(true), shop, base + i, s, max_ticks, overrides)
			rows.append(r)
			if verbose:
				print("%s seed=%d welle=%d kills=%d leben=%d t=%ds weg=%d %s" % [s, r["seed"], r["wave"], r["kills"], r["lives"], r["ticks"] / 20, r["path_len"], "(Limit)" if r["capped"] else ("SIEG" if r["won"] else "")])
	var md := _markdown(rows, names, max_ticks)
	print(md)
	if opts["md"] != "":
		_write(opts["md"], md)
	if opts["csv"] != "":
		_write(opts["csv"], _csv(rows))
	quit(0)

func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("Kann nicht schreiben: %s" % path)
		return
	f.store_string(text)

func _csv(rows: Array) -> String:
	var out := "strategy,seed,wave,kills,seconds,capped,won,lives,towers,path_len,first_leak_wave\n"
	for r in rows:
		out += "%s,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d\n" % [r["strategy"], r["seed"], r["wave"], r["kills"], r["ticks"] / 20, 1 if r["capped"] else 0, 1 if r["won"] else 0, r["lives"], r["towers"], r["path_len"], r["first_leak"]]
	return out

static func _median(a: Array) -> int:
	var b := a.duplicate()
	b.sort()
	if b.is_empty():
		return 0
	return b[b.size() / 2]

func _markdown(rows: Array, names: Array, max_ticks: int) -> String:
	var out := "### Bot-Lauf (Limit %d Min Sim-Zeit)\n\n" % (max_ticks / 1200)
	out += "| Strategie | Seeds | Welle med | min | max | Kills med | Leben med | Tuerme med | Weglaenge med | Siege | Limit erreicht |\n"
	out += "|---|---|---|---|---|---|---|---|---|---|---|\n"
	for s in names:
		var rs := rows.filter(func(r): return r["strategy"] == s)
		var w := rs.map(func(r): return r["wave"])
		out += "| %s | %d | %d | %d | %d | %d | %d | %d | %d | %d | %d |\n" % [s, rs.size(), _median(w), w.min(), w.max(),
			_median(rs.map(func(r): return r["kills"])), _median(rs.map(func(r): return r["lives"])),
			_median(rs.map(func(r): return r["towers"])), _median(rs.map(func(r): return r["path_len"])),
			rs.filter(func(r): return r["won"]).size(), rs.filter(func(r): return r["capped"]).size()]
	return out

## Wendet `pfad=wert` auf rules/shop an. Alle Schluessel inkl. des letzten muessen existieren (Tippfehler
## duerfen keinen stillen neuen Key anlegen). Gibt "" oder eine Fehlermeldung zurueck.
## Gegnertypen: enemy_types.<id>.<feld>=N.
static func _apply_set(rules: Dictionary, shop: Dictionary, kv: String) -> String:
	var parts := kv.split("=")
	if parts.size() != 2 or not parts[1].is_valid_int():
		return "erwartet pfad=ganzzahl"
	var path := parts[0].split(".")
	if path[0] == "enemy_types" and path.size() == 3:
		for t in rules["enemy_types"]:
			if t["id"] == path[1]:
				if not t.has(path[2]):
					return "unbekannter Schluessel '%s' in enemy_types.%s" % [path[2], path[1]]
				t[path[2]] = int(parts[1])
				return ""
		return "unbekannter Gegnertyp '%s'" % path[1]
	var node: Dictionary = shop[path[0]] if shop.has(path[0]) else rules
	for i in range(0 if node == rules else 1, path.size() - 1):
		if not (node.get(path[i]) is Dictionary):
			return "unbekannter Zwischenschluessel '%s'" % path[i]
		node = node[path[i]]
	if not node.has(path[-1]):
		return "unbekannter Schluessel '%s'" % path[-1]
	node[path[-1]] = int(parts[1])
	return ""
