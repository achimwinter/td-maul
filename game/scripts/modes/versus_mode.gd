class_name VersusMode
extends GameMode
## Versus (ADR-0025, CORE_IDEA_VERSUS.md): jeder gegen jeden, je Spieler ein Maul-Board, gemeinsame Wellenuhr.
## Daten: Maul-Regeln/-Shop plus Overlay `data/versus/rules.json`. Computerspieler (Lobby-Bots) moeglich.

const MAUL_DIR := "res://data/maul"
const SOLO_BOTS := 2

func _init() -> void:
	id = "versus"
	title_key = "Versus"
	subtitle_key = "Jeder gegen jeden: Wer eine Welle zuerst schafft, startet den Timer für alle. Dein Feld, deine Leben."
	data_dir = "res://data/versus"

func command_catalog() -> Array[GDScript]:
	return CommandCatalog.scripts()

func rules_required_keys() -> Array[String]:
	return ["map", "wave", "enemy_types", "start_gold", "lives", "players", "sell_permille", "economy", "versus"]

func supports_bots() -> bool:
	return true

func bot_level_options(rules: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var lv = rules.get("versus", {}).get("bot_levels")
	if lv is Dictionary:
		for k in ["easy", "normal", "hard"]:   # feste Reihenfolge schwach -> stark, weitere Stufen danach sortiert
			if lv.has(k):
				out.append(k)
		var rest: Array = lv.keys().filter(func(k): return not out.has(k))
		rest.sort()
		for k in rest:
			out.append(k)
	return out

func bot_level_default(rules: Dictionary) -> String:
	return str(rules.get("versus", {}).get("bot_level", ""))

func solo_bots() -> int:
	return SOLO_BOTS

func create_world(seed_value: int) -> SimBase:
	return VersusWorld.new(seed_value)

func world_from_dict(d: Dictionary, rules: Dictionary, shop: Dictionary) -> SimBase:
	return VersusWorld.from_dict(d, rules, shop)

func data_error(rules: Dictionary, shop: Dictionary) -> String:
	return VersusWorld.data_error(rules, shop)

## Maul-Regeln + Versus-Overlay (eine Quelle der Wahrheit fuer Tuerme, Gegner, Fraktionen).
func load_rules() -> Dictionary:
	return VersusWorld.make_rules(Registry.load_json(MAUL_DIR.path_join("rules.json")), Registry.load_json(data_dir.path_join("rules.json")))

func load_shop() -> Dictionary:
	return Registry.load_dir(MAUL_DIR.path_join("shop"))

func faction_options(rules: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var fcs = rules.get("factions")
	if fcs is Array:
		for f in fcs:
			if f is Dictionary and f.get("id") is String:
				out.append({"id": f["id"], "name": str(f.get("name", f["id"])), "text": str(f.get("text", ""))})
	return out

## Gewaehlte Fraktion je Spieler; ohne gueltige Wahl (z.B. Bots) reihum durch die Fraktionen, damit Bots unterschiedlich spielen.
func resolve_factions(players: Array, chosen: Dictionary, rules: Dictionary) -> Array:
	var opts := faction_options(rules)
	var out := []
	if opts.is_empty():
		return out
	for p in players:
		var c = chosen.get(p)
		out.append(c if c is String and faction_valid(rules, c) else opts[int(p) % opts.size()]["id"])
	return out

## Fraktionen sind an Mitspieler + Bots ausgerichtet (aufsteigend nach Spieler-id).
func start_info_error(info: Dictionary) -> String:
	var rules: Dictionary = info["rules"]
	var facs = info.get("factions", [])
	var bots = info.get("bots", [])
	var lvl = info.get("bot_level", bot_level_default(rules))
	if not bot_level_valid(rules, lvl):
		return "bot_level: unbekannte Stufe"
	if faction_options(rules).is_empty():
		return "" if facs is Array and facs.is_empty() else "factions ohne Fraktionsdaten"
	if not (bots is Array and facs is Array and facs.size() == info["players"].size() + bots.size()):
		return "factions: Laenge passt nicht zu players + bots"
	for f in facs:
		if not (f is String and faction_valid(rules, f)):
			return "factions: unbekannte Fraktion"
	return ""

func create_controller() -> ModeController:
	return _make("res://scripts/ui_versus/versus_controller.gd") as ModeController

func rejection_of(ev: Dictionary, local_player: int) -> Dictionary:
	if ev.get("player") != local_player:
		return {}
	var t: String = ev["type"]
	if t == "build_rejected" \
			or (t in ["sell_rejected", "upgrade_rejected"] and ev["reason"] in ["phase", "budget", "max", "area", "gold", "path", "locked"]):
		return {"reason": ev["reason"], "cell": ev["cell"]}
	return {}

func sample_command(player: int) -> Command:
	return BuildCommand.make(0, 0, 0, "single", Vector2i(10 + player, 10))

func _make(path: String) -> Node:
	return (load(path) as GDScript).new()
