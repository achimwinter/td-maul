# ADR-0019: Ein Repo, zwei Spielmodi (Rogue und Maul)

- **Status:** Accepted (PO-Freigabe 2026-12-01; Umsetzung in PRs laut `docs/MIGRATION_ZWEI_MODI.md`)
- **Datum:** 2026-12-01
- **Entscheider:** PO (Achim) per Auftrag; Ausarbeitung Lead Architect

## Kontext
`td-rogue` (Roguelike-TD, 100x100-Straßenkarte, Kaufen/Upgraden/Level-up) und `td-maul` (Maze-TD, 40x40, Bauen/Verkaufen/Bereit) sind zwei Spiele auf derselben Technik. `td-maul` ist ein Fork: `td-rogue/main` (99b3805) ist Vorfahre von `td-maul/main`, die Historie ist also bereits vollständig enthalten und es gibt keine Divergenz im Ursprung. Der PO will ein Repo mit Moduswahl im Menü.

Ist-Abgleich (Stand 2026-12-01):
- 56 bzw. 58 `.gd` unter `scripts/`; 49 `class_name` sind in beiden Repos gleich benannt, 25 davon mit **unterschiedlichem Inhalt** (Sim/UI/View/Runner). Nur Rogue: `BuyCommand`, `ChooseLevelUpCommand`, `UpgradeCommand`, `Utility`. Nur Maul: `BuildCommand`, `SellCommand`, `ReadyCommand`, `Pathing`, `BuildPreview`, `HudModel`, `MazeUtil`.
- Godot erlaubt jeden globalen `class_name` nur einmal. Beide Sims in einem Projekt unter den heutigen Namen sind deshalb unmöglich.
- Praktisch identisch (<= 10 Diffzeilen): `LockstepSession` (nur Roster/Fehlerpfad und die Regel-Pflichtfelder), `ParticleFx`, `CameraRig`, `TerrainView`, `SoundMap`, `HoverInfo`. Der Netz-Unterbau (`net/`), `core/`, `StateHash`, `Command`, `UiTheme`, Audio, i18n, CI sind gemeinsam.
- Stark verschieden: `SimWorld` (635 Diffzeilen), `MapDef`/`MapGen`, `WaveDirector`, `Enemy`, `Hud` (304), `WorldView` (235), `Tutorial*`, `LevelRunner` (28), Daten (`rules.json`, `data/shop`, 4 vs. 2 Shop-Dateien), Commands (Buy/Upgrade/ChooseLevelUp vs. Build/Sell/Ready).

## Entscheidung
1. **Ein Repo, ein Web-Export, Moduswahl im Hauptmenü** (Rogue | Maul, Solo/Koop je Modus). Repo bleibt `achimwinter/td-maul` (siehe Migrationsplan zu Name/URL).
2. **Zwei getrennte Sim-Pakete auf gemeinsamer Basis**, kein gemeinsames "Universal-SimWorld":
   - gemeinsam: `core/`, `net/`, `sim/command.gd`, `sim/state_hash.gd`, `core/fx` (Fixed-Point), `RngStreams`, `ui/ui_theme`, i18n, `audio/`, CI/Tools;
   - `scripts/sim_rogue/` und `scripts/sim_maul/` mit je eigener `SimWorld`, Karte, Director, Commands, Entities;
   - modusspezifisch auch `view_<modus>/` und `ui_<modus>/` (HUD, Tutorial, WorldView); gemeinsame View-Teile (`CameraRig`, `ParticleFx`, `Art`) bleiben in `view/`.
   Begründung: Die Sims teilen kaum Logik (Wegsuche/Bauen/Bereit vs. Straße/Kauf/Level-up); ein gemeinsamer Kern mit Schaltern würde beide Determinismus-Beweise (Hash/Tests) verwässern und jede Maul-Änderung gegen Rogue-Regressionen absichern müssen.
3. **`GameMode`-Schnittstelle** (`scripts/modes/game_mode.gd`, RefCounted/Resource, ein Objekt je Modus, registriert in `ModeRegistry`): `id`, `title_key`, `data_dir`, `command_catalog()`, `create_world(seed) -> SimBase` (danach `setup(rules, shop)`), `world_from_dict`, `data_error`, `content_hash`, `create_controller() -> ModeController` (Ansicht/HUD/Tutorial/Eingabe, ersetzt create_hud/view/tutorial), `rejection_of`, `rules_required_keys()`, `register_commands()`. `LevelRunner`, `Main`, `LockstepSession` kennen nur das Interface (`SimBase`: `setup`, `step`, `state_hash`, `to_dict/from_dict`, `events`, `is_lost`). Abhängigkeitsregel: `modes/` darf `sim_*`, `view_*`, `ui_*` kennen; `sim_*` kennen weder `modes/` noch einander; `net/` kennt nur `SimBase`/`Command`.
4. **Netz-Trennung je Modus:** Handshake-Feld `mode` (String-ID) in `hello` und `start`/`welcome`. Content-Hash wird über `mode` + Regeln + Shop + Command-Registry-Liste (sortierte Typnamen) gebildet. Ein Peer mit anderem Modus wird mit `reject` (Grund `mode`) abgelehnt, bevor Daten ausgetauscht werden; `PROTO` wird erhöht, alte Clients scheitern sauber. `Command.register` wird je Modus über den `command_catalog()` des gewählten Modus befüllt (Registry beim Moduswechsel leeren), eingehende Commands eines fremden Modus fallen durch `from_dict` (unbekannter Typ -> verworfen, wie heute).
5. **Daten je Modus:** `game/data/rogue/` und `game/data/maul/` (je `rules.json`, `shop/`, später Relikte etc.). Gemeinsame Dateien (z. B. Audio-Mapping) bleiben flach. `Registry.load_*` bekommt den Modus-Pfad über `GameMode.data_dir`.
6. **class_name-Kollisionen** werden mit Präfix gelöst: Maul-Klassen behalten in Phase 1 ihre Namen (läuft in Arbeit, minimaler Churn), die aus der Historie restaurierten Rogue-Klassen bekommen das Präfix `Rogue` (konkrete Liste im Migrationsplan). Gemeinsam genutzte Klassen mit minimalem Diff (z. B. `LockstepSession`) werden zusammengeführt statt dupliziert. Optional später Symmetrie (`Maul*`), nicht Teil der Migration.
7. **Historie:** keine Subtree-/Merge-Aktion nötig, die Rogue-Historie ist bereits Teil von `main`. Rogue-Code wird per `git checkout 99b3805 -- <pfad>` (bzw. `git show`) in die neuen Pfade restauriert; Tag `rogue-final` auf 99b3805 markiert den Ausgangsstand. `td-rogue` wird eingefroren (Archiv-Hinweis), nicht mehr geändert.
8. **Tests/CI je Modus:** ein Testlauf, Verzeichnisse `tests/{core,net,common}`, `tests/rogue/`, `tests/maul/`; `run_tests.gd` nimmt optional `--mode=rogue|maul|all` (CI: all, Determinismus-/Fuzz-/Koop-Tests laufen je Modus). Ein Modus-übergreifender Test prüft Handshake-Ablehnung bei falschem Modus und Registry-Isolation.

## Konsequenzen
- Einmaliger Umbau (Pfade, `class_name`, Menü); danach können beide Modi unabhängig balanciert und erweitert werden. Rogue bleibt als eingefrorener Modus ohne Pflichtpflege, sein Testsatz verhindert aber stilles Verrotten.
- Mehr Dateien, etwas Duplikation (zwei SimWorld/Hud). Bewusst in Kauf genommen gegen Kopplungsrisiko.
- Bundle-Größe steigt moderat (Rogue-Assets teilweise gemeinsam; Rogue-Tilesets/Sprites zusätzlich). Zu messen (Budget: Web-Build < +15 %).
- Netz: jede Modusänderung betrifft `PROTO`/Content-Hash; Spiele zwischen Modi sind absichtlich nicht möglich.
- ADR-0013 (Kernidee verbindlich) gilt je Modus: `CORE_IDEA.md` (Maul) bleibt Maul-Kernidee, die Rogue-Kernidee liegt in `docs/design/CORE_IDEA_ROGUE_ARCHIV.md` und wird zur verbindlichen Grundlage des Rogue-Modus (Anpassung von ADR-0013/CLAUDE.md in PR 1 der Migration; PO hat den Plan freigegeben).

## Alternativen
- **Zwei Repos beibehalten** (Status quo): kein Umbau, aber doppelte Pflege von Netz/CI/Theme und Fixes laufen auseinander; vom PO verworfen.
- **Ein Universal-SimWorld mit Modus-Schaltern:** weniger Dateien, aber Vermischung von Regeln, riskante Determinismus-Regressionen, schwer testbar; verworfen.
- **Zwei Godot-Projekte/Exporte in einem Repo:** saubere Trennung, aber zwei Web-Bundles, kein gemeinsames Menü, doppelte Autoloads; verworfen.
- **Symmetrische Umbenennung sofort (`Maul*` und `Rogue*`):** schöner, kollidiert aber mit den laufenden PRs (Zug-Mechanik) und erzeugt große Merge-Konflikte; auf später verschoben.
