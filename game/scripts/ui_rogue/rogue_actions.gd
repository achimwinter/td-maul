class_name RogueActions
extends RefCounted
## Spieleraktionen des Rogue-Modus als Commands (ADR-0019); der LevelRunner kennt sie nicht.

static func buy(runner: LevelRunner, item_id: String, cell: Vector2i) -> void:
	runner.send(RogueBuyCommand.make(runner.local_player, 0, 0, item_id, cell))

static func upgrade(runner: LevelRunner, building_id: int, stat: String) -> void:
	runner.send(RogueUpgradeCommand.make(runner.local_player, 0, 0, building_id, stat))

static func choose(runner: LevelRunner, index: int) -> void:
	runner.send(RogueChooseLevelUpCommand.make(runner.local_player, 0, 0, index))
