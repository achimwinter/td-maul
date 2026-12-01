class_name GameMode
extends RefCounted
## Ein Spielmodus (ADR-0019): bündelt Daten, Sim, Commands und Darstellung. `LevelRunner`, `Main` und
## `LockstepSession` kennen nur dieses Interface und `SimBase`. Abhaengigkeit: `modes/` darf `sim_*`,
## `view_*`, `ui_*` kennen, nie umgekehrt. Pro Modus eine Unterklasse, registriert in `ModeRegistry`.

var id := ""             ## stabile ID (Netz-Handshake, Save-Pfade), z.B. "maul"
var title_key := ""      ## i18n-Schluessel des Modus-Titels
var data_dir := ""       ## res://-Verzeichnis mit rules.json und shop/

## Command-Typen dieses Modus (Scripts); fuer Registry und Wire-Roundtrip-Test.
func command_catalog() -> Array[GDScript]:
	return []

## Oberste Regel-Schluessel, die der Start-Handshake mindestens braucht.
func rules_required_keys() -> Array[String]:
	return []

## Neue, noch nicht aufgebaute Welt (danach `setup()`).
func create_world(_seed_value: int) -> SimBase:
	return null

## Welt aus Snapshot (Resync); null bei ungueltigen Daten.
func world_from_dict(_d: Dictionary, _rules: Dictionary, _shop: Dictionary) -> SimBase:
	return null

## "" = Daten gueltig, sonst Grund.
func data_error(_rules: Dictionary, _shop: Dictionary) -> String:
	return "kein Modus"

## Hash ueber Regeln + Shop (Handshake, ADR-0014). PR 4 nimmt Modus-ID und Command-Typen dazu.
func content_hash(_rules: Dictionary, _shop: Dictionary) -> int:
	return 0

func create_hud() -> Node:
	return null

func create_view() -> Node:
	return null

func create_tutorial() -> Node:
	return null

# --- gemeinsame Helfer -----------------------------------------------------------------
func load_rules() -> Dictionary:
	return Registry.load_json(data_dir.path_join("rules.json"))

func load_shop() -> Dictionary:
	return Registry.load_dir(data_dir.path_join("shop"))

## Command-Registry auf genau die Typen dieses Modus setzen (Moduswechsel leert sie, ADR-0019).
func register_commands() -> void:
	Command.reset_registry()
	for s in command_catalog():
		Command.register(s)
