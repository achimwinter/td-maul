class_name MaulMode
extends GameMode
## Maze-TD (CORE_IDEA.md, ADR-0016/0017/0018).

func _init() -> void:
	id = "maul"
	title_key = "Maul"
	subtitle_key = "Maze-TD: Baue mit deinen Türmen ein Labyrinth, die Gegner nehmen den kürzesten Weg."
	data_dir = "res://data/maul"

func command_catalog() -> Array[GDScript]:
	return CommandCatalog.scripts()

func rules_required_keys() -> Array[String]:
	return ["map", "wave", "enemy_types", "start_gold", "lives", "players", "sell_permille", "economy"]

func create_world(seed_value: int) -> SimBase:
	return SimWorld.new(seed_value)

func world_from_dict(d: Dictionary, rules: Dictionary, shop: Dictionary) -> SimBase:
	return SimWorld.from_dict(d, rules, shop)

func data_error(rules: Dictionary, shop: Dictionary) -> String:
	return SimWorld.data_error(rules, shop)

func faction_options(rules: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var fcs = rules.get("factions")
	if fcs is Array:
		for f in fcs:
			if f is Dictionary and f.get("id") is String:
				out.append({"id": f["id"], "name": str(f.get("name", f["id"])), "text": str(f.get("text", ""))})
	return out

func resolve_factions(players: Array, chosen: Dictionary, rules: Dictionary) -> Array:
	var opts := faction_options(rules)
	var out := []
	if opts.is_empty():
		return out
	for p in players:
		var c = chosen.get(p)
		out.append(c if c is String and faction_valid(rules, c) else opts[0]["id"])
	return out

## Mit Fraktionen in den Regeln braucht der Start genau eine gueltige Fraktion je Spieler (ausgerichtet an `players`),
## ohne Fraktionen darf `factions` fehlen/leer sein.
func start_info_error(info: Dictionary) -> String:
	var rules: Dictionary = info["rules"]
	var facs = info.get("factions", [])
	if faction_options(rules).is_empty():
		return "" if facs is Array and facs.is_empty() else "factions ohne Fraktionsdaten"
	if not (facs is Array and facs.size() == info["players"].size()):
		return "factions: Laenge passt nicht zu players"
	for f in facs:
		if not (f is String and faction_valid(rules, f)):
			return "factions: unbekannte Fraktion"
	return ""

func create_controller() -> ModeController:
	return _make("res://scripts/ui_maul/maul_controller.gd") as ModeController

func rejection_of(ev: Dictionary, local_player: int) -> Dictionary:
	if ev.get("player") != local_player:
		return {}
	var t: String = ev["type"]
	if t == "build_rejected" \
			or (t in ["sell_rejected", "keep_rejected", "combine_rejected"] and ev["reason"] in ["phase", "budget", "pending", "mismatch", "max", "area"]):
		return {"reason": ev["reason"], "cell": ev["cell"]}
	return {}

func sample_command(player: int) -> Command:
	return BuildCommand.make(0, 0, 0, "single", Vector2i(10 + player, 10))

## Web-Messwert Wegsuche (?nettest=bench, #4): mittlere Mikrosekunden je Bau-Probe in einem Serpentinen-Maze,
## mit Schnellpfad und mit voller BFS (Worst-Case). Ergebnis in window.__result.
func web_bench() -> Dictionary:
	var r: Dictionary = Registry.load_json("res://data/maul/rules.json")
	r["wave"]["first_build_ticks"] = 10000000
	r["start_gold"] = 100000
	var w := SimWorld.new(1)
	w.setup(r, Registry.load_dir("res://data/maul/shop"))
	for y in [6, 10, 14, 18, 22]:
		var off := 0 if (y / 6) % 2 == 0 else 1
		for x in range(4 + off * 3, 22 + off * 3):
			if x < 25 and x % 7 != 3:
				w.try_build(0, "single", Vector2i(x, y))
	var out := {"towers": w.buildings.size()}
	for mode in ["fast", "full"]:
		w.map.fast_path_enabled = mode == "fast"
		var rng := RngStreams.new(3)
		var t0 := Time.get_ticks_usec()
		var n := 60
		for i in n:
			w.map.fields_if_blocked(Vector2i(rng.range_int("b", 26), rng.range_int("b", 26)))
			w.map.invalidate_probe()
		out["us_" + mode] = (Time.get_ticks_usec() - t0) / n
	return out

## UI-Klassen per Pfad statt per class_name: haelt die Kompilierung von `LevelRunner`/`LockstepSession`
## (die ModeRegistry kennen) frei von der Node-/Autoload-Abhaengigkeit der Darstellung (Tests, Headless).
func _make(path: String) -> Node:
	return (load(path) as GDScript).new()
