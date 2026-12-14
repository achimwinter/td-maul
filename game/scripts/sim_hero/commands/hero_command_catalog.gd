class_name HeroCommandCatalog
extends RefCounted
## Command-Typen des Hero-Modus (ADR-0026). Den Katalog je Modus liefert `GameMode.command_catalog()`.

static func scripts() -> Array[GDScript]:
	return [MoveHeroCommand, CastAbilityCommand, LearnAbilityCommand, BuyUnitCommand, BuyUpgradeCommand]

static func register_all() -> void:
	for s in scripts():
		Command.register(s)
