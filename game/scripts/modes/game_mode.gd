class_name GameMode
extends RefCounted
## Ein Spielmodus (ADR-0019): bündelt Daten, Sim, Commands und Darstellung. `LevelRunner`, `Main` und
## `LockstepSession` kennen nur dieses Interface und `SimBase`. Abhaengigkeit: `modes/` darf `sim_*`,
## `view_*`, `ui_*` kennen, nie umgekehrt. Pro Modus eine Unterklasse, registriert in `ModeRegistry`.

var id := ""             ## stabile ID (Netz-Handshake, Save-Pfade), z.B. "maul"
var title_key := ""      ## i18n-Schluessel des Modus-Namens (Menue-Knopf, Lobby), z.B. "Maul"
var subtitle_key := ""   ## i18n-Schluessel der Kurzbeschreibung (Untertitel im Hauptmenue)
var data_dir := ""       ## res://-Verzeichnis mit rules.json und shop/

## Erscheint der Modus im Hauptmenue? (Modi ohne Darstellung, z.B. Hero in H1, nicht.)
func in_menu() -> bool:
	return true

## Gibt es Koop (Lobby/Netz) fuer diesen Modus? 
func supports_coop() -> bool:
	return true

## Gibt es ein Tutorial? (Menuepunkt "Tutorial")
func has_tutorial() -> bool:
	return true

## Maximale Zahl Computergegner im Solo-Menue (Reihe 1..n).
func solo_bots_max() -> int:
	return 3

## Regel-Overrides fuer das Solo-Spiel mit `bots` Computergegnern (z.B. Teamgroesse); Standard keine.
func solo_rules(_bots: int) -> Dictionary:
	return {}

## Ueberschrift der Auswahlreihe im Menue (i18n-Schluessel): Fraktion, bei Hero der Held.
func faction_caption() -> String:
	return "Fraktion"

## Command-Typen dieses Modus (Scripts); fuer Registry und Wire-Roundtrip-Test.
func command_catalog() -> Array[GDScript]:
	return []

## Kennt der Modus Computerspieler (Lobby-Bots, ADR-0025)?
func supports_bots() -> bool:
	return false

## Waehlbare Bot-Stufen (Namen, schwach -> stark) laut Regeldaten; leer = keine Stufenwahl.
func bot_level_options(_rules: Dictionary) -> Array[String]:
	return []

## Standardstufe laut Regeldaten ("" ohne Stufen).
func bot_level_default(_rules: Dictionary) -> String:
	return ""

func bot_level_valid(rules: Dictionary, level) -> bool:
	return level is String and level in bot_level_options(rules)

## Mindestzahl Teilnehmer (Menschen + Bots), damit der Host starten darf (Standard 1; Teammodi 2).
func min_participants() -> int:
	return 1

## Kurzer Lobby-Hinweis (z.B. Teamaufteilung) zu `humans` Menschen und `bots` Bots; "" = keiner.
func lobby_hint(_humans: int, _bots: int, _rules: Dictionary) -> String:
	return ""

## Computerspieler im Solo-Spiel (Standard 0).
func solo_bots() -> int:
	return 0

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

## Sortierte Typnamen des Command-Katalogs (Teil des Content-Hash).
func command_type_names() -> Array[String]:
	var names: Array[String] = []
	for s in command_catalog():
		names.append(s.new().type_name())
	names.sort()
	return names

## Content-Hash fuer den Handshake (ADR-0014/0019): Modus-ID + Regeln + Shop + sortierte Command-Typen.
## Zwei Modi (oder Builds mit anderem Command-Satz) koennen so nie denselben Hash haben.
func content_hash(rules: Dictionary, shop: Dictionary) -> int:
	var h := StateHash.new()
	h.add_string(id)
	h.add_string(JSON.stringify(rules, "", true))
	h.add_string(JSON.stringify(shop, "", true))
	h.add_string(",".join(command_type_names()))
	var v := h.value()
	return v if v != 0 else 1

## Fraktionen (Paket E): waehlbare Fraktionen laut Regeldaten als [{id, name, text}] (name/text sind i18n-Schluessel).
## Leer = der Modus hat keine Fraktionswahl (Menue und Lobby zeigen dann nichts).
func faction_options(_rules: Dictionary) -> Array[Dictionary]:
	return []

## Gueltige Fraktionswahl `faction` laut `rules`? (Lobby-Nachrichten, Menue)
func faction_valid(rules: Dictionary, faction: String) -> bool:
	for o in faction_options(rules):
		if o["id"] == faction:
			return true
	return false

## Fraktionen aller Spieler fuer den Start: `chosen` = Lobby-Wahl (player_id -> Fraktions-id, evtl. unvollstaendig oder
## ungueltig), Ergebnis ausgerichtet an `players` (ungueltig/fehlend = Standardfraktion). Leer, wenn es keine Fraktionen gibt.
func resolve_factions(_players: Array, _chosen: Dictionary, _rules: Dictionary) -> Array:
	return []

## "" oder Grund, warum die Zusatzfelder des Start-Handshakes (z.B. `factions`) ungueltig sind. Pruefung auf dem Client.
func start_info_error(_info: Dictionary) -> String:
	return ""

## Darstellung/Eingabe des Modus (HUD, Welt-Ansicht, Tutorial, Tastatur/Klick); null = kein Modus.
## `Main` kennt nur `ModeController` (modes/mode_controller.gd), nie Hud/WorldView eines Modus.
func create_controller() -> ModeController:
	return null

## Meldung fuer den lokalen Spieler zu einem Sim-Ereignis (abgelehnte Aktion): {"reason", "cell"} oder {}.
## Der `LevelRunner` leitet das als Signal `build_rejected` weiter, ohne Ereignistypen zu kennen.
func rejection_of(_ev: Dictionary, _local_player: int) -> Dictionary:
	return {}

## Web-Messwert (`?nettest=bench`, Debug-Export): Ergebnis-Dictionary; leer, wenn der Modus keinen hat.
func web_bench() -> Dictionary:
	return {}

## Eine harmlose Beispielaktion (Netz-Selbsttest im Browser); null, wenn der Modus keine hat.
func sample_command(_player: int) -> Command:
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
