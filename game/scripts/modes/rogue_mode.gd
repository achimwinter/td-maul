class_name RogueMode
extends GameMode
## Roguelike-TD (Straßenkarte, Kaufen/Upgraden/Level-up). Eingefroren aus `rogue-final` restauriert (ADR-0019).

func _init() -> void:
	id = "rogue"
	title_key = "Rogue"
	subtitle_key = "Roguelike-TD: Gegner folgen der Straße, kaufe und verbessere Türme."
	data_dir = "res://data/rogue"

func command_catalog() -> Array[GDScript]:
	return RogueCommandCatalog.scripts()

func rules_required_keys() -> Array[String]:
	return ["map", "wave", "enemy", "upgrades", "levels", "levelup", "start_gold", "base_hp"]

func create_world(seed_value: int) -> SimBase:
	return RogueSimWorld.new(seed_value)

func world_from_dict(d: Dictionary, rules: Dictionary, shop: Dictionary) -> SimBase:
	return RogueSimWorld.from_dict(d, rules, shop)

func data_error(rules: Dictionary, shop: Dictionary) -> String:
	return RogueSimWorld.data_error(rules, shop)

func create_controller() -> ModeController:
	return (load("res://scripts/ui_rogue/rogue_controller.gd") as GDScript).new() as ModeController

func sample_command(player: int) -> Command:
	return RogueBuyCommand.make(0, 0, 0, "single", Vector2i(10 + player, 10))
