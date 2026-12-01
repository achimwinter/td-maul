extends SceneTree
## Bot-Balancing-Harness (headless). Bots spielen NUR ueber Commands (tools/bot.gd).
## Aufruf: godot --headless --path game -s tools/bot_runner.gd -- --seeds=20 --strategy=balanced
## Optionen:
##   --seeds=N            Anzahl Seeds je Strategie (Standard 10)
##   --seed-base=N        erster Seed (Standard 1000)
##   --strategy=a,b|all   Strategien (Standard all)
##   --max-minutes=N      Sim-Zeit-Limit je Spiel (Standard 40)
##   --csv=PFAD           Einzelspiele als CSV schreiben
##   --md=PFAD            Markdown-Auswertung zusaetzlich in Datei schreiben
##   --levelup=a,b,c,d    Level-up-Prioritaet ueberschreiben (Ablation), Strategie-Name bekommt Suffix
##   --bot=k=v,...        Bot-Parameter ueberschreiben (Ablation): upgrade_share, switch_wave, w_single/w_area/w_gold_gen/w_exp_gen
##   --set=a.b=v,c.d=v    rules.json-Werte fuer Szenarien ueberschreiben (nur Laufzeit, Daten bleiben unveraendert); Level-up: levelup.<option_id>.amount=N; unbekannte Schluessel => Fehler (Exit 2)
##   --verbose            jedes Spiel einzeln ausgeben

const BotScript := preload("res://tools/rogue/bot.gd")

func _init() -> void:
	var opts := {"seeds": "10", "seed-base": "1000", "strategy": "all", "max-minutes": "40", "csv": "", "md": "", "levelup": "", "set": "", "bot": ""}
	var verbose := false
	for a in OS.get_cmdline_user_args():
		if a == "--verbose":
			verbose = true
		elif a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1]
	var rules: Dictionary = Registry.load_json("res://data/rogue/rules.json")
	var shop: Dictionary = Registry.load_dir("res://data/rogue/shop")
	for kv in String(opts["set"]).split(",", false):
		var err := _apply_set(rules, shop, kv)
		if err != "":
			printerr("--set %s: %s" % [kv, err])
			quit(2)
			return
	var names: Array = Array(BotScript.STRATEGIES.keys()) if opts["strategy"] == "all" else Array(String(opts["strategy"]).split(","))
	var n_seeds := int(opts["seeds"])
	var base := int(opts["seed-base"])
	var max_ticks := int(opts["max-minutes"]) * 60 * RogueSimWorld.TICKS_PER_SECOND
	var rows: Array = []
	var overrides := {}
	if opts["levelup"] != "":
		overrides["levelup"] = Array(String(opts["levelup"]).split(","))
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
				print("%s seed=%d welle=%d level=%d kills=%d t=%ds %s" % [s, r["seed"], r["wave"], r["level"], r["kills"], r["ticks"] / 20, "(Limit)" if r["capped"] else ""])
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
	var out := "strategy,seed,wave,level,kills,seconds,capped,buildings,gold_end,spent_total,first_leak_wave\n"
	for r in rows:
		out += "%s,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d\n" % [r["strategy"], r["seed"], r["wave"], r["level"], r["kills"], r["ticks"] / 20, 1 if r["capped"] else 0, r["buildings"], r["gold"], r["spent"], r["first_leak"]]
	return out

static func _median(a: Array) -> int:
	var b := a.duplicate()
	b.sort()
	if b.is_empty():
		return 0
	return b[b.size() / 2]

func _markdown(rows: Array, names: Array, max_ticks: int) -> String:
	var out := "### Bot-Lauf (Limit %d Min Sim-Zeit)\n\n" % (max_ticks / 1200)
	out += "| Strategie | Seeds | Welle med | min | max | Level med | Kills med | Dauer med (s) | Limit erreicht | Gebaeude med | 1. Leck (Welle med) |\n"
	out += "|---|---|---|---|---|---|---|---|---|---|---|\n"
	for s in names:
		var rs := rows.filter(func(r): return r["strategy"] == s)
		var w := rs.map(func(r): return r["wave"])
		var capped := rs.filter(func(r): return r["capped"]).size()
		out += "| %s | %d | %d | %d | %d | %d | %d | %d | %d | %d | %d |\n" % [s, rs.size(), _median(w), w.min(), w.max(),
			_median(rs.map(func(r): return r["level"])), _median(rs.map(func(r): return r["kills"])),
			_median(rs.map(func(r): return r["ticks"] / 20)), capped, _median(rs.map(func(r): return r["buildings"])), _median(rs.map(func(r): return r["first_leak"]))]
	out += "\n#### Gold auf der Hand zu Wellenbeginn (Median ueber Seeds, nur Spiele die die Welle erreichten)\n\n"
	var marks := [2, 5, 10, 15, 20, 30, 40, 60]
	out += "| Strategie |" + "".join(marks.map(func(m): return " W%d |" % m)) + "\n|---|" + "---|".repeat(marks.size()) + "\n"
	for s in names:
		var rs := rows.filter(func(r): return r["strategy"] == s)
		out += "| %s |" % s
		for m in marks:
			var v := []
			for r in rs:
				if r["gold_curve"].has(m):
					v.append(r["gold_curve"][m])
			out += " %s |" % (str(_median(v)) if not v.is_empty() else "-")
		out += "\n"
	return out

## Wendet `pfad=wert` auf rules/shop an. Alle Schluessel inkl. des letzten muessen existieren (Tippfehler
## duerfen keinen stillen neuen Key anlegen). Gibt "" oder eine Fehlermeldung zurueck.
static func _apply_set(rules: Dictionary, shop: Dictionary, kv: String) -> String:
	var parts := kv.split("=")
	if parts.size() != 2 or not parts[1].is_valid_int():
		return "erwartet pfad=ganzzahl"
	var path := parts[0].split(".")
	if path[0] == "levelup" and path.size() == 3:   # levelup.<option_id>.amount=N
		for opt in rules["levelup"]["options"]:
			if opt["id"] == path[1]:
				if not opt.has(path[2]):
					return "unbekannter Schluessel '%s' in levelup.%s" % [path[2], path[1]]
				opt[path[2]] = int(parts[1])
				return ""
		return "unbekannte Level-up-Option '%s'" % path[1]
	var node: Dictionary = shop[path[0]] if shop.has(path[0]) else rules
	for i in range(0 if node == rules else 1, path.size() - 1):
		if not (node.get(path[i]) is Dictionary):
			return "unbekannter Zwischenschluessel '%s'" % path[i]
		node = node[path[i]]
	if not node.has(path[-1]):
		return "unbekannter Schluessel '%s'" % path[-1]
	node[path[-1]] = int(parts[1])
	return ""
