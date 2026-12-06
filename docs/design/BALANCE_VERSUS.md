# Versus: Bot-Stufen und Wellen-Druck (V3, ADR-0025)

Stand: 2026-12-07. **Alle Werte sind Annahmen/Platzhalter**, zu bestaetigen mit dem PO (Playtest mit Menschen fehlt).

## Bot-Stufen (Daten)
`data/versus/rules.json` -> `versus.bot_levels` (Strategiewerte des Maze-Bots `TdBot`, im Content-Hash), Standard `versus.bot_level = "normal"`. Pro Bot ueberschreibbar (`VersusWorld.set_bot_level(p, name)`, vor Tick 0; Stufe im Hash und Snapshot `bot_lv`). Erlaubte Schluessel: `decide_every` (Ticks zwischen Entscheidungen, Standard 10), `row_gap`, `first_row`, `gap_width`, `towers_base`, `towers_min`, `stone_share_permille` (Ganzzahlen 1..1000, sonst `data_error`).

| Stufe | decide_every | towers_base | stone_share |
|---|---|---|---|
| easy | 200 (10 s) | 1 | 250 |
| normal | 10 | 4 | 400 |
| hard | 6 | 10 | 400 |

Menue/Lobby waehlen die Stufe noch nicht (nur Standard `normal`, UI folgt).

## Messung
Werkzeug `game/tools/versus_runner.gd` (headless, nur Commands): `godot --headless --path game -s tools/versus_runner.gd -- --seeds=24 --levels=easy,normal,hard` (`;` trennt Aufstellungen, `--set=versus.bot_levels.hard.towers_base=8`, `--rotate`, `--md=`). Sitzplaetze rotieren je Seed. "Platz o." = mittlere Platzierung (1 = Sieger, kleiner ist besser).

### Endstand (24 Seeds, 3 Spieler bzw. 2 Spieler)
| Aufstellung | Stufe | Siege | Platz o. | Ausgeschieden in Welle (med) |
|---|---|---|---|---|
| easy,normal,hard | easy | 6/24 | 2,33 | 32 |
| easy,normal,hard | normal | 8/24 | 2,00 | 34 |
| easy,normal,hard | hard | 10/24 | 1,67 | 35 |
| easy,hard | easy | 8/24 | 1,67 | 32 |
| easy,hard | hard | 16/24 | 1,33 | 35 |
| normal x3 | normal | 24/72 | 2,00 | 35 |

Spiel dauert median 32-36 Wellen, ca. 31-37 Min Sim-Zeit; kein Spiel erreicht das Limit (60 Min) oder Welle 50.

### Erkenntnisse
- Die Stufen ordnen sich richtig (easy < normal < hard), aber der Abstand ist klein: ein Bot spielt dieselbe Strategie, Gold und die Welle bestimmen das Ende. Hard gewinnt gegen easy zu 2/3.
- Gegner-Staerke ist die dominante Groesse: Boards scheiden gehaeuft um Welle 25 (Luftwelle, jede 5.; Ursache nicht naeher untersucht) bzw. 32-35 aus. Mit `hp_per_player_permille = 0` (Versus) und `lives 20` endet ein Spiel ohne Menschen nach ca. 33 Min. Das Ziel "Spiel nicht laenger als 40 Min" ist damit erreicht, ohne Wellen-Druck-Werte anzufassen.
- Wellen-Druck (`next_wave_ticks 200`, `cap_ticks 2400`, `first_wave_ticks 1200`) bleibt unveraendert: Bots beenden Wellen meist vor dem Cap, die Uhr tickt also durch den Schnellsten (der Wettbewerbs-Kern). Eine Gegenprobe mit anderen Uhrwerten steht aus.
- Einzelne Variantenlaeufe mit 12 Seeds streuen stark (4/12 bis 9/12 Siege bei gleicher Staerke): Schlussfolgerungen erst ab >= 24 Seeds. Gute Stellschraube fuer "hard": `towers_base` (10 -> 8/12 gegen normal; 2 und 4 brachten keinen Vorteil), fuer "easy": seltene Entscheidungen (`decide_every` 200).

## Offen
- Menue/Lobby-Wahl der Bot-Stufe, Start-Info/Netz (Stufe als Daten reicht bis dahin, kein Protokoll noetig).
- Menschen-Playtest: fuehlt sich normal wie ein fairer Gegner an? Der Bot nutzt Meisterstufen/Relikte nicht.
- Wellenuhr-Werte (10 s / 120 s) mit Menschen pruefen.
