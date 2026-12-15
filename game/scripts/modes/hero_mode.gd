class_name HeroMode
extends GameMode
## Hero Line Wars (CORE_IDEA_HERO_LINE_WARS.md, ADR-0026): Teams, je Spieler eine Lane und ein Held, Einheiten nur senden.
## H2: Solo mit Darstellung, HUD und Heldensteuerung (`ui_hero/`, `view_hero/`). H3: Koop/Lobby (bis 4 Spieler inkl. Bots),
## Teams automatisch (Menschen zuerst, Bots fuellen auf), Computerspieler = `HeroBot` als Sim-Akteur (`HeroWorld.set_bots`).
## Daten: `data/hero/rules.json` + `data/hero/shop/` (Helden, Einheiten, Upgrades; kind-Feld). "Fraktion" = Heldenwahl.

func _init() -> void:
	id = "hero_lines"
	title_key = "Hero Line Wars"
	subtitle_key = "Team gegen Team: Steuere deinen Helden, sende Einheiten und halte deine Basis."
	data_dir = "res://data/hero"

func supports_coop() -> bool:
	return true

func has_tutorial() -> bool:
	return false

func supports_bots() -> bool:
	return true    # Solo-Gegner und Lobby-Bots (`HeroBot` in der Sim)

## Solo wie Koop: 3 Computerspieler = 2 gegen 2 mit KI-Mitspieler (Menschen bilden zuerst ein Team, Bots fuellen auf).
func solo_bots() -> int:
	return 3

func solo_bots_max() -> int:
	return 3

## Solo-Regeln: 1 Gegner = 1 gegen 1, 2 Gegner = jeder gegen jeden (3 Teams), 3 = 2 gegen 2.
func solo_rules(bots: int) -> Dictionary:
	return {"players": 1 + bots, "team_size": 1 if bots == 2 else 2}

## Hero braucht mindestens zwei Teilnehmer (Menschen + Bots), sonst gibt es keinen Gegner.
func min_participants() -> int:
	return 2

## Lobby-Hinweis: Teamaufteilung bei `humans` Menschen und `bots` Bots, z.B. "Team 1: 2 Spieler · Team 2: 2 Bots".
func lobby_hint(humans: int, bots: int, rules: Dictionary) -> String:
	var n := humans + bots
	if n < 2 or not (rules.get("team_size") is int and rules.get("max_teams") is int):
		return ""
	var ids: Array = []
	for i in n:
		ids.append(i)
	var bot_ids: Array = ids.slice(humans)
	var teams := HeroWorld.assign_teams(ids, bot_ids, rules["team_size"], rules["max_teams"])
	var parts: PackedStringArray = []
	for t in teams.max() + 1:
		var h := 0
		var b := 0
		for i in n:
			if teams[i] == t:
				if i < humans:
					h += 1
				else:
					b += 1
		parts.append("%s %d: %s" % [tr("Team"), t + 1, ", ".join(_team_text(h, b))])
	return " · ".join(parts)

func _team_text(h: int, b: int) -> PackedStringArray:
	var out: PackedStringArray = []
	if h > 0:
		out.append(tr("%d Spieler") % h)
	if b > 0:
		out.append(tr("%d Bots") % b)
	return out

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
	var bots = info.get("bots", [])
	if not bots is Array:
		return "bots: keine Liste"
	var total: int = info["players"].size() + bots.size()
	var rules: Dictionary = info["rules"]
	if total < min_participants() or total > int(rules["team_size"]) * int(rules["max_teams"]):
		return "Teilnehmerzahl ausserhalb des Erlaubten"
	if facs.is_empty():
		return ""
	if facs.size() != total:
		return "factions: Laenge passt nicht zu players + bots"
	for f in facs:
		if not (f is String and faction_valid(info["rules"], f)):
			return "factions: unbekannter Held"
	return ""

func sample_command(player: int) -> Command:
	return MoveHeroCommand.make(player, 0, 0, 3000, 2400)
