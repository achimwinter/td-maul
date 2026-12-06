class_name CommandCatalog
extends RefCounted
## Command-Typen des Maul-Modus fuer die Deserialisierung (Koop). Neue Commands hier eintragen.
## Den Katalog je Modus liefert `GameMode.command_catalog()` (ADR-0019).

static func scripts() -> Array[GDScript]:
	return [BuildCommand, SellCommand, ReadyCommand, UpgradeCommand, RelicCommand]

static func register_all() -> void:
	for s in scripts():
		Command.register(s)
