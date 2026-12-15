# Software-Architektur & Modulplan

## Leitprinzipien
1. **Simulation und Darstellung strikt getrennt.** `sim/` kennt keine Nodes, Sprites oder Sound. `view/` liest nur Sim-Zustand. So ist Koop, Replay, Test und Balancing möglich.
2. **Deterministische Fixed-Tick-Sim** (20 Ticks/s, Ablauf siehe ADR-0015), Integer-/Fixed-Point-Mathe wo möglich, RNG nur über benannte Streams aus dem Run-Seed.
3. **Command-basiertes Koop (Lockstep mit Input-Delay).** Spieleraktionen sind serialisierbare `Command`s, die zu Tick N ausgeführt werden. Kein Sync einzelner Gegner nötig. Alle ~1s tauschen Peers einen State-Hash; Abweichung -> Host schickt Snapshot (Resync).
4. **Datengetrieben.** Türme, Gegner, Relikte, Wellen sind `.tres`/JSON in `data/`, keine Hardcodes. Neue Inhalte = neue Datei.
5. **Kommunikation über Signale/EventBus**, keine Querverweise zwischen Modulen.
6. **Web-Constraints:** single-thread, GL Compatibility, kleine Bundles, Assets komprimiert, keine Compute-Shader.

## Schichten
```
 ui/ , view/        Darstellung, Eingabe  ──► erzeugt Commands
        │ liest                              │
        ▼                                    ▼
 sim/  (deterministisch, headless-testbar) ◄── net/ (Lockstep, Transport)
        │ nutzt
        ▼
 data/ (Definitionen)      core/ (EventBus, RNG, Save, Registry)
```

## Ordnerstruktur (`game/`)
| Pfad | Verantwortung |
|---|---|
| `scripts/core/` | `EventBus`, `RngStreams`, `Registry` (lädt data/), `SaveService` (user://), `Settings`, `Log` |
| `scripts/sim/` (gemeinsam: `Command`, `StateHash`, `SimBase`), `scripts/sim_maul/` (inkl. `SimEntity`) und `scripts/sim_rogue/` (`Rogue*`, eigene Sim) | `SimWorld` (Tick-Loop, zweiphasig: Gegner/Director, dann Gebäude; Snapshot/State-Hash, Raster-Zielsuche), `Command` + `commands/` (Build, Sell, Upgrade, Ready; Katalog `CommandCatalog`; Kauf-Prüfung `SimWorld.try_build`, rein lesend `preview_build`; Upgrade in place `try_upgrade`/`preview_upgrade`, Kaufmodell ADR-0022; Bereit-Abstimmung `roster`/`ready_flags`, ADR-0017), `StateHash`, `SimEntity` |
| `scripts/sim_maul/map/` | `MapDef` (26x26-Feld laut `rules.map`, Spawn/Checkpoints/Ziel, Sperrzonen, Felsen, Koop-Bauzonen `assign_areas`/`areas_hash`, Hindernisse, Flowfields, Fingerprint), `MapGen` (seedbasierte Checkpoint-Platzierung, natürliche Felsen `rocks`), `Pathing` (Integer-BFS-Flowfield, fester Tie-Break; ADR-0016) |
| `scripts/sim_maul/enemies/` | `Enemy` (folgt dem Flowfield, Typ aus `rules.enemy_types`; Flieger `flying` fliegen die Luftlinie über Felsen/Türme), `WaveDirector` (Bau-/Wellenphase, Typ-Plan, HP-Wachstum) |
| `scripts/sim_maul/buildings/` | `Building`, `Tower` (1x1, single/area/slow/poison/stone, Hitscan, Besitzer bekommt Kill-Gold) |
| `scripts/net/` | `Transport` (WebRTC), `Signaling` (Copy/Paste, später Relay), `Lobby`, `LockstepSession`, `ResyncService` |
| `scripts/view/` | Sim->Node-Brücke: Sprites, Animationen, Partikel, Kamera, Lichter, Treffer-Feedback („Juice“) |
| `scripts/view/` + `scripts/view_maul/` im Detail | `WorldView` (Sprites, y-Sortierung, Effekte, konsumiert `runner.shots`/`runner.events`), `TerrainView` (TileMapLayer-Boden, Weg-Autotiling, Deko mit Wind-Shader), `ParticleFx` (gepoolte CPUParticles2D), `Art` (Atlas/Manifest-Zugriff `assets/sprites/world.json`), `CameraRig`. Nur lesend auf der Sim; Ereignisse kommen aus `world.events`/`world.fired`, nie aus privaten Sim-Feldern. |
| `scripts/ui/` + `ui/` | Hauptmenü, Lobby, HUD (Kopfzeile mit Gold je Spieler/Phase/Leben/Welle/Weglänge/Bereit/Weg-Overlay, Turmwahl, Auswahl + Verkaufen), Tutorial, Optionen; reine Modelle `HudModel` (Texte/Zustände) und `BuildPreview` (Geisterbild: Grund, neuer Weg), beide headless getestet; `UiTheme` (zentrales Theme mit Typ-Varianten, Icons aus dem Atlas) |
| `scripts/sim_hero/` | Hero Line Wars (ADR-0026): `HeroWorld : SimBase` (Teams, je Spieler Lane + Held, Einkommen, Einheiten senden, Team-Leben), `HeroMap` (Zonen/Lanes in Zentikacheln), `HeroActor`/`HeroUnit` (Ganzzahl-Zustand), `HeroMath`, `HeroBot` (Computerspieler als Sim-Akteur), `commands/` (`MoveHero`, `CastAbility`, `LearnAbility`, `BuyUnit`, `BuyUpgrade`, Katalog `HeroCommandCatalog`) |
| `scripts/view_hero/` | `HeroView` (Node2D, `_draw`: Zonen, Lanes, Basen, Einheiten, Helden, Effekte aus `runner.events`; nur lesend auf `HeroWorld`) |
| `scripts/ui_hero/` | `HeroController` (`ModeController`: Eingabe, Kamera), `HeroHud` (CanvasLayer: Gold/Einkommen/Team-Leben, Held, Faehigkeiten, Einheiten/Upgrades), reine Modelle `HeroHudModel` (Texte/Zustaende), `HeroInputModel` (Tasten/Klicks -> Aktion), `HeroActions` (Commands ueber `LevelRunner.send`), `HeroHelpPanel`; Modelle headless getestet (`tests/hero/test_hero_ui.gd`), HUD/View/Controller nicht (Autoload `Settings`) |
| `assets/` | `sprites/` (Atlas), `tiles/` (Terrain-/Deko-Tileset), `particles/`, `shaders/`, `audio/`, `fonts/` + Import-Konventionen; erzeugt mit `tools/art/` (siehe `docs/ART.md`) |
| `data/hero/` | `rules.json` (Karte/Zonen/Lanes, Team-Leben, Einkommen, Heldenregeln), `shop/` (Felder `kind` = hero/unit/upgrade: Helden mit 4 Faehigkeiten, 8 Einheiten, 7 Upgrades); Text-Felder `name`/`text` sind i18n-Schluessel |
| `data/maul/` | `rules.json`, `shop/`; früher `towers/`, `enemies/`, `waves/`, `relics/`, `events/`, `maps/` |
| `tests/` | GUT/gdUnit4: Sim-Tests headless, Determinismus-Test (gleicher Seed+Commands = gleicher Hash) |

## Zwei Spielmodi (ADR-0019, im Umbau)
Layout (ADR-0019, umgesetzt): gemeinsam `core/`, `net/`, `audio/`, `sim/{command,state_hash,sim_base}` (`Fx` liegt in `core/`), `view/` (CameraRig, ParticleFx, Art), `ui/` (UiTheme, Menü mit Moduswahl, `UiPrefs`); je Modus `sim_<modus>/`, `view_<modus>/`, `ui_<modus>/`, `data/<modus>/`, Tests `tests/{core,net,common}`, `tests/maul/`, `tests/rogue/`. `modes/` (`GameMode`, `ModeRegistry`, `MaulMode`, `RogueMode`, `ModeController`) verbindet sie. Maul-Klassen behalten ihre Namen, Rogue-Klassen tragen das Präfix `Rogue` (`test_no_duplicate_class_names`). `LevelRunner`/`Main`/`LockstepSession`/`Net` kennen nur `GameMode`/`SimBase`/`ModeController`: `runner.sim` ist `SimBase`, die Modus-UI castet selbst (`sim_world`-Property in `ui_<modus>/`, `view_<modus>/`); Eingabe/Aktionen je Modus in `ui_<modus>/<modus>_controller.gd` bzw. `*_actions.gd` (Commands). Die Command-Registry gilt je aktivem Modus (`GameMode.register_commands()`), `Wire`/`SimWorld` registrieren nichts. Darstellungs-Factories laden per Pfad (`load()`), damit `modes/` nicht von Node-/Autoload-Klassen kompiliert abhängt. Dev: `-- --mode=rogue|maul` wählt den Modus ohne Menü; Tests: `tests/run_tests.gd -- --mode=rogue|maul|all`. Details: `docs/MIGRATION_ZWEI_MODI.md`.

## Hero Line Wars (ADR-0026): Schichten und Abhängigkeitsregeln
- `sim_hero/` kennt nur `sim/` (`SimBase`, `Command`, `StateHash`) und `core/`; weder `modes/`, `net/`, `view_hero/` noch `ui_hero/` (Lint `test_net_and_sim_do_not_know_other_layers`). Ganzzahl-Sim, keine Floats, kein Zufall.
- `view_hero/` und `ui_hero/` lesen `HeroWorld` (`runner.sim as HeroWorld`), schreiben nur ueber Commands (`HeroActions` -> `LevelRunner.send`). Computerspieler laufen als `HeroBot` innerhalb von `HeroWorld.step` (`set_bots`, Zustand im Hash/Snapshot), nie ueber Commands von aussen: Solo und Koop sind identisch.
- `ui_hero/` darf `view_hero/` kennen (Controller baut die Ansicht), `view_hero/` kennt `ui_hero/HeroHudModel` nur fuer Anzeigehilfen (`secs`). `modes/HeroMode` laedt den Controller per `load()` (keine harte Abhaengigkeit modes -> ui).
- Hero-spezifische Modus-Hooks (`GameMode`): `supports_coop()`, `has_tutorial()`, `solo_bots_max()`, `solo_rules(bots)`, `faction_caption()`, `min_participants()`, `lobby_hint()`; Koop/Lobby seit H3 (PROTO 5, Teams automatisch aus Roster + Bots).
- Koordinaten: Zentikacheln (1 Kachel = 100) in der Sim, `HeroView.K` rechnet nur in der Ansicht in Pixel um.

## Abhängigkeitsregeln
- Zielregeln mit Modi: `modes/` darf `sim_*`, `view_*`, `ui_*` kennen; `sim_*` kennen weder `modes/` noch einander; `net/` kennt nur `SimBase`/`Command`.
- `sim/*` darf nur `core/` und `data/` kennen.
- `view/`, `ui/` dürfen `sim/` lesen, aber nur via Commands schreiben.
- `net/` kennt `sim/Command` und `core/`, nichts aus `view/`/`ui/`.
- Run-Ablauf: derzeit `level_runner.gd` (startet `SimWorld`, treibt Ticks); ein eigenes `roguelike/`-Modul ist für spätere Meta-Progression geplant.

## Spieler-Flow
Hauptmenü -> (Solo | Koop) -> Maze-Feld (26x26, Felsen und Checkpoints aus Seed; im Koop eigene Bauzonen je Spieler) -> Bauphase/Welle im Wechsel, Bauen/Verkaufen -> Leben 0 (Niederlage) oder Welle 50 (Sieg). Bereit-Command beendet die Bauphase vorzeitig (ADR-0017). Siehe `CORE_IDEA.md`, ADR-0016.

## Wichtige Entscheidungen
- **Lockstep statt Snapshot-Replikation:** TD hat viele Gegner; Commands sind winzig, Browser-WebRTC-Bandbreite spielt keine Rolle. Preis: strikte Determinismus-Disziplin (Tests von Anfang an).
- **Floats:** GDScript-Floats sind auf derselben Engine/Plattform meist stabil, aber nicht garantiert zwischen Browsern. Sim rechnet daher mit Integer (z.B. 1/1000 Einheiten) oder Fixed-Point.
- **Max. Spieler:** 2 zuerst, Architektur für 4.
- **Saturation:** wachsende Werte saturieren bei `Fx.SAT` (2^40), Promille-Faktoren in Daten < 2^22; Details und Tick-Reihenfolge: ADR-0015.

## Zwei Content-Hashes (bewusst)
`SimWorld.content_hash` (Regeln + Shop, Teil des State-Hashs; erkennt abweichende Daten im laufenden Spiel) und `GameMode.content_hash` (Modus + Regeln + Shop + Command-Typen, im Handshake; erkennt fremden Modus/Protokollstand vor dem Start) sind absichtlich getrennt: der Handshake-Hash muss vor dem Erzeugen einer Welt vergleichbar sein, der State-Hash braucht keine Modus-/Command-Typen.
