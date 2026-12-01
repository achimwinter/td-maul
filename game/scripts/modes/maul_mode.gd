class_name MaulMode
extends GameMode
## Maze-TD (CORE_IDEA.md, ADR-0016/0017/0018).

func _init() -> void:
	id = "maul"
	title_key = "TD Maul"
	data_dir = "res://data/maul"

func command_catalog() -> Array[GDScript]:
	return CommandCatalog.scripts()

func rules_required_keys() -> Array[String]:
	return ["map", "wave", "enemy_types", "start_gold", "lives", "players", "sell_permille"]

func create_world(seed_value: int) -> SimBase:
	return SimWorld.new(seed_value)

func world_from_dict(d: Dictionary, rules: Dictionary, shop: Dictionary) -> SimBase:
	return SimWorld.from_dict(d, rules, shop)

func data_error(rules: Dictionary, shop: Dictionary) -> String:
	return SimWorld.data_error(rules, shop)

func content_hash(rules: Dictionary, shop: Dictionary) -> int:
	return SimWorld.content_hash_of(rules, shop)

func create_hud() -> Node:
	return _make("res://scripts/ui_maul/hud.gd")

func create_view() -> Node:
	return _make("res://scripts/view_maul/world_view.gd")

func create_tutorial() -> Node:
	return _make("res://scripts/ui_maul/tutorial.gd")

## UI-Klassen per Pfad statt per class_name: haelt die Kompilierung von `LevelRunner`/`LockstepSession`
## (die ModeRegistry kennen) frei von der Node-/Autoload-Abhaengigkeit der Darstellung (Tests, Headless).
func _make(path: String) -> Node:
	return (load(path) as GDScript).new()
