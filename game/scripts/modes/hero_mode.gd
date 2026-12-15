class_name HeroMode
extends GameMode
## Hero Line Wars (CORE_IDEA_HERO_LINE_WARS.md, ADR-0026): Teams, je Spieler eine Lane und ein Held, Einheiten nur senden.
## H2: Solo mit Darstellung, HUD und Heldensteuerung (`ui_hero/`, `view_hero/`); Gegner sind Computerspieler aus
## `HeroSoloBot` (UI-Seite, sendet Commands), kein Koop/Lobby bis H3.
## Daten: `data/hero/rules.json` + `data/hero/shop/` (Helden, Einheiten, Upgrades; kind-Feld). "Fraktion" = Heldenwahl.

func _init() -> void:
	id = "hero_lines"
	title_key = "Hero Line Wars"
	subtitle_key = "Team gegen Team: Steuere deinen Helden, sende Einheiten und halte deine Basis."
	data_dir = "res://data/hero"

func supports_coop() -> bool:
	return false   # Lobby/Netz folgen in H3

func has_tutorial() -> bool:
	return false

func supports_bots() -> bool:
	return true    # Solo-Gegner (Menue: 1 oder 2); die Sim kennt keine Bots, `HeroSoloBot` spielt sie

func solo_bots() -> int:
	return 1

func solo_bots_max() -> int:
	return 2

## Solo: jeder spielt fuer sich (ein Team je Spieler, eine Lane): 1 Gegner = 1 gegen 1, 2 Gegner = 3 Teams.
func solo_rules(bots: int) -> Dictionary:
	return {"players": 1 + bots, "team_size": 1}

func faction_caption() -> String:
	return "Held"

func create_controller() -> ModeController:
	return (load("res://scripts/ui_hero/hero_controller.gd") as GDScript).new() as ModeController

## Abgelehnte Aktionen des lokalen Spielers: `reason` = "<was>:<grund>" (z.B. "cast:mana"); die Zelle ist ohne Bedeutung.
func rejection_of(ev: Dictionary, local_player: int) -> Dictionary:
	if ev.get("type") == "rejected" and ev.get("player") == local_player:
		return {"reason": "%s:%s" % [ev["what"], ev["reason"]], "cell": Vector2i.ZERO}
	return {}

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

## Helden als waehlbare "Fraktionen" (name/text sind i18n-Schluessel, siehe translations.csv).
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
