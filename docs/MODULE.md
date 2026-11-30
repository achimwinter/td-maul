# Software-Architektur & Modulplan

## Leitprinzipien
1. **Simulation und Darstellung strikt getrennt.** `sim/` kennt keine Nodes, Sprites oder Sound. `view/` liest nur Sim-Zustand. So ist Koop, Replay, Test und Balancing möglich.
2. **Deterministische Fixed-Tick-Sim** (z.B. 30 Ticks/s), Integer-/Fixed-Point-Mathe wo möglich, RNG nur über benannte Streams aus dem Run-Seed.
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
| `scripts/sim/` | `SimWorld` (Tick-Loop), `Command` + Subklassen (PlaceTower, Upgrade, Sell, PickReward, AbilityUse), `StateHash` |
| `scripts/sim/map/` | Grid, Tiles, Pfad/Flow-Field, Bauplätze, Kartengenerierung (seedbasiert) |
| `scripts/sim/enemies/` | Gegner-Entities, Bewegung, Status-Effekte, Spawner, Wellen-Director |
| `scripts/sim/towers/` | Turm-Entities, Targeting, Upgrades, Auren, Synergien |
| `scripts/sim/combat/` | Projektile, Schaden-Pipeline (Resistenzen, Crits, Modifikatoren), Tode/Loot |
| `scripts/sim/economy/` | Gold, Kosten, Zinsen, geteilte vs. persönliche Ressourcen im Koop |
| `scripts/sim/progression/` | EXP/Level, Level-up-Optionen (Roguelike-Wahl), Modifikatoren |
| `scripts/net/` | `Transport` (WebRTC), `Signaling` (Copy/Paste, später Relay), `Lobby`, `LockstepSession`, `ResyncService` |
| `scripts/view/` | Sim->Node-Brücke: Sprites, Animationen, Partikel, Kamera, Lichter, Treffer-Feedback („Juice“) |
| `scripts/view/` im Detail | `WorldView` (Sprites, y-Sortierung, Effekte, konsumiert `runner.shots`/`runner.events`), `TerrainView` (TileMapLayer-Boden, Weg-Autotiling, Deko mit Wind-Shader), `ParticleFx` (gepoolte CPUParticles2D), `Art` (Atlas/Manifest-Zugriff `assets/sprites/world.json`), `CameraRig`. Nur lesend auf der Sim; Ereignisse kommen aus `world.events`/`world.fired`, nie aus privaten Sim-Feldern. |
| `scripts/ui/` + `ui/` | Hauptmenü, Lobby, HUD, Turmmenü, Draft-Screen, Run-Karte, Optionen; `UiTheme` (zentrales Theme mit Typ-Varianten, Icons aus dem Atlas) |
| `assets/` | `sprites/` (Atlas), `tiles/` (Terrain-/Deko-Tileset), `particles/`, `shaders/`, `audio/`, `fonts/` + Import-Konventionen; erzeugt mit `tools/art/` (siehe `docs/ART.md`) |
| `data/` | `towers/`, `enemies/`, `waves/`, `relics/`, `events/`, `maps/` |
| `tests/` | GUT/gdUnit4: Sim-Tests headless, Determinismus-Test (gleicher Seed+Commands = gleicher Hash) |

## Abhängigkeitsregeln
- `sim/*` darf nur `core/` und `data/` kennen.
- `view/`, `ui/` dürfen `sim/` lesen, aber nur via Commands schreiben.
- `net/` kennt `sim/Command` und `core/`, nichts aus `view/`/`ui/`.
- `roguelike/` steuert Run-Ablauf, startet `SimWorld` pro Level.

## Spieler-Flow
Hauptmenü -> (Solo | Koop) -> Endlos-Level (100x100, generiert aus Seed) -> Wellen, Kaufen/Upgraden, Level-up-Wahl -> Basis fällt -> Ergebnis (erreichte Welle). Siehe `docs/DESIGN.md`.

## Wichtige Entscheidungen
- **Lockstep statt Snapshot-Replikation:** TD hat viele Gegner; Commands sind winzig, Browser-WebRTC-Bandbreite spielt keine Rolle. Preis: strikte Determinismus-Disziplin (Tests von Anfang an).
- **Floats:** GDScript-Floats sind auf derselben Engine/Plattform meist stabil, aber nicht garantiert zwischen Browsern. Sim rechnet daher mit Integer (z.B. 1/1000 Einheiten) oder Fixed-Point.
- **Max. Spieler:** 2 zuerst, Architektur für 4.
