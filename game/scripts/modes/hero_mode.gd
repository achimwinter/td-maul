class_name HeroMode
extends GameMode
## Hero Line Wars (CORE_IDEA_HERO_LINE_WARS.md, ADR-0026): Teams, je Spieler eine Lane und ein Held, Einheiten nur senden.
## H1: nur die Sim (headless), noch keine Darstellung/kein Menuepunkt (`in_menu` false, kein Controller).
## Daten: `data/hero/rules.json` + `data/hero/shop/` (Helden, Einheiten, Upgrades; kind-Feld). "Fraktion" = Heldenwahl.

func _init() -> void:
	id = "hero_lines"
	title_key = "Hero Line Wars"
	subtitle_key = "Team gegen Team: Steuere deinen Helden, sende Einheiten und halte deine Basis."
	data_dir = "res://data/hero"

func in_menu() -> bool:
	return false

func command_catalog() -> Array[GDScript]:
	return HeroCommandCatalog.scripts()

func rules_required_keys() -> Array[String]:
	return ["players", "team_size", "max_teams", "start_gold", "base_income", "income_every", "team_lives", "map", "hero"]

func create_world(seed_value: int) -> SimBase:
	return HeroWorld.new(seed_value)

func world_from_dict(d: Dictionary, rules: Dictionary, shop: Dictionary) -> SimBase:
	return HeroWorld.from_dict(d, rules, shop)

func data_error(rules: Dictionary, shop: Dictionary) -> String:
	return HeroWorld.data_error(rules, shop)

## Helden als waehlbare "Fraktionen" (Name/Text sind deutsche Klartexte bis zur UI in H2).
func faction_options(_rules: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var shop := load_shop()
	for k in shop:
		if shop[k] is Dictionary and shop[k].get("kind") == "hero":
			out.append({"id": shop[k]["id"], "name": str(shop[k].get("name", k)), "text": str(shop[k].get("text", ""))})
	out.sort_custom(func(a, b): return a["id"] < b["id"])
	return out

## Gewaehlter Held je Spieler; ohne gueltige Wahl reihum durch die (sortierten) Helden.
func resolve_factions(players: Array, chosen: Dictionary, rules: Dictionary) -> Array:
	var opts := faction_options(rules)
	var out := []
	if opts.is_empty():
		return out
	for i in players.size():
		var c = chosen.get(players[i])
		out.append(c if c is String and faction_valid(rules, c) else opts[i % opts.size()]["id"])
	return out

func start_info_error(info: Dictionary) -> String:
	var facs = info.get("factions", [])
	if not facs is Array:
		return "factions: keine Liste"
	if facs.is_empty():
		return ""
	if facs.size() != info["players"].size():
		return "factions: Laenge passt nicht zu players"
	for f in facs:
		if not (f is String and faction_valid(info["rules"], f)):
			return "factions: unbekannter Held"
	return ""

func sample_command(player: int) -> Command:
	return MoveHeroCommand.make(player, 0, 0, 3000, 2400)
