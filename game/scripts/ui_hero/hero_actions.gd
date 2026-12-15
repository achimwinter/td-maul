class_name HeroActions
extends RefCounted
## Spieleraktionen des Hero-Modus als Commands (Muster `MaulActions`): alles laeuft ueber `LevelRunner.send`.

static func move(runner: LevelRunner, x: int, y: int) -> void:
	runner.send(MoveHeroCommand.make(runner.local_player, 0, 0, x, y))

static func cast(runner: LevelRunner, index: int, x := 0, y := 0) -> void:
	runner.send(CastAbilityCommand.make(runner.local_player, 0, 0, index, x, y))

static func learn(runner: LevelRunner, index: int) -> void:
	runner.send(LearnAbilityCommand.make(runner.local_player, 0, 0, index))

static func send_units(runner: LevelRunner, unit_id: String, count: int, target: int) -> void:
	runner.send(BuyUnitCommand.make(runner.local_player, 0, 0, unit_id, count, target))

static func upgrade(runner: LevelRunner, upgrade_id: String) -> void:
	runner.send(BuyUpgradeCommand.make(runner.local_player, 0, 0, upgrade_id))
