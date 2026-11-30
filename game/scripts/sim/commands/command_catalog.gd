class_name CommandCatalog
extends RefCounted
## Registriert alle Command-Typen für die Deserialisierung (Koop). Neue Commands hier eintragen.

static func register_all() -> void:
	Command.register(BuyCommand)
	Command.register(UpgradeCommand)
	Command.register(ChooseLevelUpCommand)
