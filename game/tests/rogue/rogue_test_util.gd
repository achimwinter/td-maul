class_name RogueTestUtil
extends RefCounted
## Hilfen der Rogue-Tests (ADR-0019): Modus-Objekt, Runner im Rogue-Modus, Content-Hash.

static func mode() -> GameMode:
	return ModeRegistry.get_mode("rogue")

static func runner() -> LevelRunner:
	var r := LevelRunner.new()
	r.mode = mode()
	return r

static func content_hash(rules: Dictionary, shop: Dictionary) -> int:
	return mode().content_hash(rules, shop)

## Command-Registry auf den Rogue-Modus setzen (Tests, die Commands per Wire/from_dict dekodieren).
static func register() -> void:
	mode().register_commands()
