# ADR-0016: Maze-Feld, Turmgröße 1x1 und deterministische Wegsuche

- **Status:** Accepted (Turmgröße: Empfehlung für den Start, per Folge-ADR änderbar)
- **Datum:** 2026-12-01
- **Entscheider:** Gameplay-Engineering (Fork TD Maul, Meilenstein A)

## Kontext
`CORE_IDEA.md` (Fork TD Maul) ersetzt die generierte Straße durch ein offenes Feld: Türme sind Wegblocker, Gegner laufen den kürzesten freien Weg Spawn -> 3 Checkpoints -> Ziel. Offen waren Turmgröße (1x1 oder 2x2 wie Maul TD) und die Wegsuche (Determinismus, Web-Performance).

## Entscheidung
**Turmgröße 1x1** für den Start. Gründe: kleinere Befehle/Zustand (eine Kachel = ein Hindernis), einfachere Bau-Prüfung (ein Flowfield-Test pro Bau), feinere Maze-Formen auf einem 40x40-Feld, kein Sonderfall für Teilüberlappung/Ausrichtung auf Touch-Eingabe. 2x2 bleibt möglich (Hindernismaske statt Einzelzelle, `Building` bekäme `size`); dann Folge-ADR.

**Feld:** 40x40 (`rules.map`), Spawn/Ziel fest aus den Daten, je Checkpoint eine Kachel in einer Datenregion, gewürfelt über `RngStreams` Stream `mapgen` (seed-deterministisch). Zonen (Chebyshev-Radius `zone_radius`) um Spawn, Checkpoints und Ziel sind nicht bebaubar.

**Wegsuche (`Pathing`, `MapDef`):** je Teilstrecke (Spawn->CP1, CP1->CP2, CP2->CP3, CP3->Ziel) ein BFS-Flowfield (Distanz in Schritten, 4er-Nachbarschaft, rückwärts vom Teilziel, Integer, kein Heap). Ein Gegner wählt bei jeder Ankunft auf einer Kachel den Nachbarn mit der kleinsten Distanz; **Tie-Break fest**: Nachbarn in der Reihenfolge rechts, unten, links, oben, der erste gewinnt. Erst bei Ankunft entscheiden heißt: Änderungen am Maze wirken sofort auf alle Gegner (Neuberechnung ohne Pfadspeicher).

**Neuberechnung nur bei Änderung:** die Felder werden bei Bau (4 BFS, probeweise), Verkauf und Snapshot-Restore neu berechnet, sonst nie (`MapDef.fields_version` zählt, Test sichert das). Messung (Headless, Linux): ~1,7 ms je Bau-Versuch; Web-Budget grob 2-4x langsamer, bleibt unkritisch. Fließt in keinen Hash ein, ist aber vollständig aus Seed + Turmliste ableitbar.

**Bau-Regeln (`SimWorld.try_build`, Grund als Event `build_rejected`):** abgelehnt bei ungültiger Kachel/Zone/Spieler/Typ (`invalid`), belegter Kachel (`occupied`), zu wenig Gold des Spielers (`gold`), Gegner steht auf oder läuft zu der Kachel (`enemy`: `cur` oder `nxt` des Gegners), oder wenn danach ein Teilweg (Spawn bzw. ein Checkpoint zum nächsten Ziel) oder irgendein lebender Gegner von seiner nächsten Kachel zu seinem Teilziel unerreichbar wäre (`blocked`). Verkaufen: nur eigene Türme, Erstattung `sell_permille` (500 = 50 %) des bezahlten Preises.

**Spielzustand:** Gold je Spieler (`golds[player]`, Index = player_id), gemeinsame Leben (`lives`), Kill-Gold geht an den Besitzer des tötenden Turms (konstant je Gegnertyp). Rogue-Shop, Level-up, EXP, Upgrades und Hilfsgebäude entfallen (Daten, Commands, Tests).

**Wellen:** `WaveDirector` mit Phase Bauphase (Timer in Ticks) -> Wellenphase; je Welle ein Typ (`wave.cycle`, jede `boss_every`-te Welle der Boss), konstante Anzahl je Typ, HP exponentiell, Wellenende wenn alles gespawnt und tot/am Ziel. Sieg nach `win_wave`.

## Konsequenzen
- Neue Commands `build`, `sell`; alte `buy`/`upgrade`/`choose_levelup` entfallen. Snapshot/State-Hash decken Gold je Spieler, Leben, Direktor-Phase/Timer, Gegner (Kachel, nächste Kachel, Teilstrecke, Typ) und Türme (Kachel, Besitzer, Preis) ab; Karte (Checkpoints) wird aus dem Seed rekonstruiert und per Fingerprint im Hash geprüft.
- View/UI kennen das Maze noch nicht (nur Kompilierfähigkeit, Meilenstein B).
- Gleichstand-Wege (viele gleich kurze Pfade) werden durch den festen Tie-Break zu einem einzigen "Gegner-Schienenweg" je Feldkonstellation; gewollt für Determinismus, Maze-Spieler sehen so vorhersagbare Wege.
- Einzelne Türme im offenen Feld verlängern den Weg nicht (viele gleich kurze Wege); erst Wände tun das. Das ist Spielprinzip (Mazing), keine Sim-Eigenheit.

## Alternativen
- **2x2-Türme:** näher an Maul TD, aber gröberes Raster bei 40x40 und mehr Sonderfälle; zurückgestellt.
- **A* je Gegner:** teuer bei vielen Gegnern und Änderungen; Flowfield ist pro Änderung konstant, pro Gegner O(1).
- **Euklidische/8er-Nachbarschaft:** Diagonalen erschweren das "Dichtmachen" des Mazes und Float-/Wurzelmathematik; 4er-Nachbarschaft ist integer-rein und robust.
