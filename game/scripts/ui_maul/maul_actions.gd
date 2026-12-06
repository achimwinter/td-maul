class_name MaulActions
extends RefCounted
## Spieleraktionen des Maul-Modus als Commands (ADR-0019): ersetzt die frueheren Helfer im LevelRunner,
## der keine modusspezifischen Commands kennt. Alles laeuft ueber `LevelRunner.send`.

static func build(runner: LevelRunner, item_id: String, cell: Vector2i) -> void:
	runner.send(BuildCommand.make(runner.local_player, 0, 0, item_id, cell))

static func sell(runner: LevelRunner, cell: Vector2i) -> void:
	runner.send(SellCommand.make(runner.local_player, 0, 0, cell))

static func upgrade(runner: LevelRunner, cell: Vector2i, path := "") -> void:
	runner.send(UpgradeCommand.make(runner.local_player, 0, 0, cell, path))

static func ready(runner: LevelRunner, value := true) -> void:
	runner.send(ReadyCommand.make(runner.local_player, 0, 0, value))

static func relic(runner: LevelRunner, index: int) -> void:
	runner.send(RelicCommand.make(runner.local_player, 0, 0, index))
