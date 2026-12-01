class_name CommandCatalog
extends RefCounted
## Registriert alle Command-Typen für die Deserialisierung (Koop). Neue Commands hier eintragen.

static func register_all() -> void:
	Command.register(BuildCommand)
	Command.register(SellCommand)
	Command.register(ReadyCommand)
	Command.register(KeepCommand)
	Command.register(CombineCommand)
