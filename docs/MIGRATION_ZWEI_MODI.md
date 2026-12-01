# Migrationsplan: Ein Repo, zwei Spielmodi (ADR-0019)

Stand 2026-12-01. Nur Plan, kein Code geändert. `td-rogue` wird ausschließlich gelesen.

## Voraussetzung (Gate)
Start **erst nach Merge** aller laufenden Maul-PRs: Review-Fixes #4-#7 (PR #8, gemergt) und Meilenstein C (Zug-Mechanik, ADR-0018), sowie offener Sim-Arbeiten des gameplay-engineers. Grund: Die Migration verschiebt/benennt fast alle Sim-/UI-Dateien um; parallele PRs würden massiv konfligieren. Zwischen den PRs unten nichts anderes mergen (Feature-Freeze, kurze Fenster).

## Befund: konkrete Unterschiede (Abgleich per `diff`/`grep` beider Repos)
**Dateien nur Rogue:** `data/shop/{exp_gen,gold_gen}.json`, `sim/buildings/utility.gd`, `sim/commands/{buy,upgrade,choose_levelup}_command.gd`, Tests `test_map_gen`, `test_shop_towers`, `test_upgrades_levelup` (+ `test_level`, `test_towers`-uids).
**Dateien nur Maul:** `sim/commands/{build,sell,ready}_command.gd`, `sim/map/pathing.gd`, `ui/{build_preview,hud_model}.gd`, Tests `maze_util`, `test_maze_build`, `test_maze_map`, `test_pathing`, `test_ready`, `test_review_fixes`, `test_hud_model`, `test_bench_path`.
**Gleiche Pfade, verschiedener Inhalt (Modus-spezifisch):** `sim/sim_world`, `sim/map/{map_def,map_gen}`, `sim/enemies/{enemy,wave_director}`, `sim/buildings/{building,tower}`, `sim/commands/command_catalog`, `level_runner`, `main`, `ui/{hud,tutorial,tutorial_model,help_panel,item_info,hover_info,main_menu}`, `view/{world_view,terrain_view}`, `data/rules.json`, `data/shop/{single,area}.json`, `translations.csv` (176 vs. 165 Zeilen), 14 Tests.
**Gleiche Pfade, fast identisch (zusammenführen):** `net/lockstep_session` (8 Zeilen: Roster, `build_world` null-Pfad, Pflichtfelder der Regeln), `view/{particle_fx,camera_rig}` (4/8), `audio/sound_map` (9), `net/web_selftest` (31), `tools/{bot,bench*}`.
**Unverändert gemeinsam:** `core/`, `net/` (außer oben), `sim/{command,state_hash,fx}`, `ui/{ui_theme,options_menu,pause_menu,...}`, `audio/`, `assets/`, CI/Workflows, `tools/{art,audio,ci,net,web}`.
**rules.json:** Rogue: `map{100x100,roads,margin}`, `start_gold`, `base_hp`, `wave{...extra_every_waves}`, `enemy`, `upgrades`, `levels`, `levelup`. Maul: `players`, `map{40x40,zone_radius,spawn,goal,checkpoint_regions}`, `lives`, `sell_permille`, `wave{build_ticks,cycle,boss_*,win_wave}`, `enemy_types[]`. Keine Schnittmenge außer `start_gold`, Wellenbasis (`hp0`, `hp_growth_permille`, `spawn_gap_ticks`); jeder Modus validiert sein eigenes Schema (`rules_required_keys()` statt hartkodierter Liste in `LockstepSession`).
**Commands:** Rogue `buy`, `upgrade`, `choose_levelup`; Maul `build`, `sell`, `ready`. Registry heute global (`Command.register`).

## Ziel-Layout (`game/`)
```
scripts/core/ net/ audio/            gemeinsam
scripts/sim/        command.gd, state_hash.gd, fx.gd, sim_base.gd (neu, Interface)
scripts/sim_rogue/  (SimWorld, map/, enemies/, buildings/, commands/)  -> Klassen mit Praefix Rogue
scripts/sim_maul/   (SimWorld, map/, enemies/, buildings/, commands/)  -> Klassen unveraendert
scripts/modes/      game_mode.gd, mode_registry.gd, rogue_mode.gd, maul_mode.gd
scripts/view/       gemeinsam: CameraRig, ParticleFx, Art
scripts/view_rogue/ view_maul/       WorldView, TerrainView je Modus
scripts/ui/         gemeinsam: UiTheme, Optionen, Pause, MainMenu(+Moduswahl)
scripts/ui_rogue/ ui_maul/           Hud, Tutorial, TutorialModel, HelpPanel, ItemInfo, HoverInfo
data/rogue/ data/maul/               rules.json, shop/
tests/{core,net,common}/ tests/rogue/ tests/maul/
```

## class_name-Kollisionen: Umbenennungsliste
Regel: Maul behält seine Namen, die Rogue-Kopie bekommt `Rogue`-Präfix (Ausnahmen unten). Beim Restaurieren per sed/`class_name`-Ersetzung plus Referenzen im Rogue-Teilbaum.

| Modus-spezifisch (Rogue-Kopie wird) | | |
|---|---|---|
| `SimWorld` -> `RogueSimWorld` | `MapDef` -> `RogueMapDef` | `MapGen` -> `RogueMapGen` |
| `WaveDirector` -> `RogueWaveDirector` | `Enemy` -> `RogueEnemy` | `Building` -> `RogueBuilding` |
| `Tower` -> `RogueTower` | `Utility` -> `RogueUtility` | `CommandCatalog` -> `RogueCommandCatalog` |
| `BuyCommand`/`UpgradeCommand`/`ChooseLevelUpCommand` -> `Rogue*` (Typnamen im Wire bleiben `buy`/`upgrade`/`choose_levelup`) | `WorldView` -> `RogueWorldView` | `TerrainView` -> `RogueTerrainView` |
| `Hud` -> `RogueHud` | `Tutorial` -> `RogueTutorial` | `TutorialModel` -> `RogueTutorialModel` |
| `HelpPanel` -> `RogueHelpPanel` | `ItemInfo` -> `RogueItemInfo` | `HoverInfo` -> `RogueHoverInfo` |
| `LevelRunner` -> gemeinsam, siehe unten | `TdBot` -> `RogueBot` | `Bench` -> `RogueBench` |

Zusammenführen statt umbenennen (ein Exemplar, ggf. über `GameMode` parametrisiert): `LevelRunner`, `LockstepSession`, `MainMenu` (Moduswahl), `WebSelfTest`, `ParticleFx`, `CameraRig`, `SoundMap`. Ohne Kollision (nur ein Repo hat sie): alle übrigen Namen (`Pathing`, `BuildPreview`, `HudModel`, `MazeUtil`, `Build/Sell/ReadyCommand`). Auf Autoload-Namen (`Game`, `Net`, `Settings`, `Audio`) achten: gemeinsam, kein Konflikt. Vor PR 3 `grep -rhoE '^class_name \w+'` über den Zielbaum; ein Test prüft Duplikate (Godot meldet sie sonst nur beim Import).

## Netz/Modus-Trennung
- `hello`/`welcome`/`start`: Feld `mode`; Host lehnt abweichenden Modus mit `reject` (Grund `mode`) ab, Client bricht ebenso ab. `PROTO` +1.
- Content-Hash = Hash über `mode`, Regeln, Shop und sortierte Command-Typnamen des Modus (`SimWorld.content_hash_of` erweitern).
- `Command` kennt Registry je aktivem Modus (Leeren/Neuaufbau beim Start über `GameMode.command_catalog()`); fremde Typen werden verworfen (Test).
- Lobby/Menü zeigen den Modus; Copy/Paste-Codes enthalten den Modus (verständliche Fehlermeldung statt Hash-Mismatch).

## Repo-Name, URL, Titel, td-rogue
- Repo bleibt `achimwinter/td-maul` bis zum PO-Entscheid; **Empfehlung:** Umbenennung auf ein neutrales `td-arena`-ähnliches Dach erst nach PR 7 (GitHub leitet alte URLs weiter, Pages-URL ändert sich aber: `og:url` in `game/web/shell.html`, README, Deploy anpassen). Titel im Spiel: "TD Maul" als Dachtitel behalten oder neutraler Arbeitstitel, Modi als "Rogue" und "Maul". PO-Frage (siehe unten).
- `td-rogue`: Pages-Seite zuletzt auf eine statische Hinweisseite mit Link/Redirect zur neuen URL umstellen, Repo-README auf "archiviert, weiter in td-maul", dann Archivieren. **Das macht nur der PO bzw. mit ausdrücklicher Freigabe** (Schreibzugriff auf td-rogue ist derzeit untersagt).
- Spielstände (`user://`): Save-Pfade je Modus trennen (`user://rogue/`, `user://maul/`), `Settings` gemeinsam.

## History-Handling
Nichts zu tun: `td-rogue/main` (99b3805) ist Vorfahre von `td-maul/main`; die gesamte Historie (82 Commits) steckt bereits im Repo. `git subtree`/`merge --allow-unrelated-histories` entfällt. Empfehlung: Tag `rogue-final` auf 99b3805, Rogue-Code per `git checkout rogue-final -- game/<pfad>` nach `sim_rogue/` etc. restaurieren und per `git mv`/Umbenennung nachziehen (Blame bleibt über `git log --follow` erreichbar). Falls td-rogue vor dem Einfrieren noch Commits bekommt: als Remote hinzufügen und gezielt cherry-picken (gemeinsame Basis vorhanden).

## CI/Tests je Modus
- `run_tests.gd`: Argument `--mode=rogue|maul|all`, Standard `all`; Suites nach Verzeichnis. CI führt `all` aus (Laufzeit grob Summe, Ziel < 10 Min; sonst Matrix-Job je Modus).
- Pflicht je Modus: Determinismus-, Snapshot-, Fuzz-, Exploit-, Koop-Lockstep-, Langzeit-Resync-Tests, Daten-Validierung. Neu: `test_mode_handshake` (Ablehnung falscher Modus, Registry-Isolation, Content-Hash unterscheidet Modi), `test_no_duplicate_class_names`.
- `balance.yml`/Bot: `tools/bot_runner.gd` mit Modusparameter. Smoke (`tools/web/smoke.mjs`) startet beide Modi (Solo).
- `tests/maze_util.gd` bleibt unter `tests/maul/`; Rogue-Tests nutzen eigene Hilfen.

## Reihenfolge in kleinen PRs (Aufwand in Agent-Tagen, ca.)
| PR | Inhalt | Aufwand |
|---|---|---|
| 1 | Docs: ADR-0019 angenommen, MODULE/PLAN/ARCHITEKTUR/CLAUDE.md/ADR-0013 auf zwei Modi, Tag `rogue-final` | 0,5 |
| 2 | Refactor ohne Verhaltensänderung: Maul-Sim nach `sim_maul/`, `view_maul/`, `ui_maul/`, `data/maul/` (nur Verschieben, Pfade in Tests/Workflows/Registry); alle 230+ Tests grün | 1 |
| 3 | `GameMode`/`SimBase`/`ModeRegistry`; `LevelRunner`, `Main`, `LockstepSession` auf Interface; Pflichtfelder/Command-Catalog aus dem Modus; nur Maul registriert | 1,5 |
| 4 | Netz: `mode` im Handshake, Content-Hash, `PROTO` +1, Ablehnungstests | 1 |
| 5 | Rogue restaurieren: `sim_rogue/`, `view_rogue/`, `ui_rogue/`, `data/rogue/` mit `Rogue`-Präfixen, Tests nach `tests/rogue/`, i18n-Schlüssel (Präfix `rogue.`/`maul.` oder getrennte CSV-Blöcke) | 2 |
| 6 | Menü: Moduswahl, Titel/Texte, Save-Pfade je Modus, Tutorial je Modus, Hilfe | 1 |
| 7 | CI `--mode`, Smoke beider Modi, Bundle-Größe messen, Doku/UEBERGABE | 0,5 |
| 8 | Repo-Name/Pages-URL/`og:url`; td-rogue-Hinweis (nur mit PO-Freigabe) | 0,5 |
Summe etwa 8 Agent-Tage; jeder PR einzeln mergebar, `main` bleibt in jedem Schritt spielbar (Rogue erscheint erst ab PR 6 im Menü).

## Risiken
- **Merge-Konflikte** mit laufenden Maul-Features -> Gate oben, PR 2 schnell mergen.
- **class_name-Duplikate** lassen sich erst beim Import erkennen; Test + `grep`-Skript in PR 5.
- **Koop-Regression** durch Handshake/`PROTO`: Lockstep-/Resync-Tests je Modus, echter Zwei-Browser-Test fehlt weiterhin (bereits offen).
- **Rogue verrottet** (Änderungen an `core/`/`net/` brechen es): Tests laufen in CI, Rogue gilt als eingefroren, Fixes nur bei Bruch.
- **Bundle/Startzeit** im Web wächst (zwei Sprite-/Tile-Sätze): Messung in PR 7, ggf. Assets modusweise laden.
- **i18n/CSV-Konflikte** (176 vs. 165 Zeilen, gleiche Schlüssel mit anderem Text): Schlüssel je Modus präfixen, Test `test_no_orphan_csv_keys` je Modus.
- **Determinismus:** `SimBase` darf keine neue Abhängigkeit (Zeit, Zufall) einführen; Hash-Format je Modus bleibt, nur Content-Hash ändert sich (Replays/Baselines neu erzeugen).
- **Dokumentation/Kernidee:** zwei verbindliche Kernideen (ADR-0013 anpassen), PO-Freigabe nötig.

## Offene Fragen an den PO
1. Dachname/Repo-Name und Spieltitel nach der Zusammenlegung (Vorschlag: Repo/Titel bleiben vorerst "TD Maul", Modi "Rogue"/"Maul", Umbenennung zuletzt).
2. Soll Rogue danach weiterentwickelt werden oder nur eingefroren mitlaufen (Pflegeaufwand)?
3. Darf der td-rogue-Hinweis/Archivierung später vom Team gesetzt werden (derzeit nur Lesezugriff)?
4. Koop zwischen Modi bleibt ausgeschlossen (Annahme): ok?
