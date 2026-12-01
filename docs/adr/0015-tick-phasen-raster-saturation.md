# ADR-0015: Tick-Phasen, Gegner-Raster und Saturation

- **Status:** Accepted (Fork TD Maul: Tick-Ablauf ohne EXP/Level-up, siehe ADR-0016)
- **Datum:** 2026-12-01
- **Entscheider:** Lead Architect, Gameplay-Engineering

## Kontext
ADR-0004/0008 fordern Determinismus und Integer-Mathe, legen aber nicht fest, in welcher Reihenfolge ein Tick abläuft, wie die Zielsuche (Performance-Raster, #39) Gleichstände entscheidet und wie Überläufe im Endlos-Modus verhindert werden. Diese Details sind determinismusrelevant und müssen auf allen Peers identisch sein.

## Entscheidung
**Tickrate:** 20 Ticks/s (`SimWorld.TICKS_PER_SECOND`). 1 Kachel/s = 50/1000 Kachel pro Tick, Reste werden exakt mitgeführt (`Enemy._rem`).

**Tick-Ablauf (`SimWorld.step`):**
1. Commands dieses Ticks, sortiert nach (Spieler, seq, kanonischer Inhalt), ausführen.
2. Sekundenerträge (Gold/EXP pro Sekunde) jede volle Sekunde.
3. Phase 1: alle Nicht-Gebäude (WaveDirector, Gegner) in id-Reihenfolge. Spawns dieses Ticks werden im selben Tick noch bewegt.
4. Gegner-Raster bauen (Counting-Sort, Zellen 4x4 Kacheln, je Zelle id aufsteigend).
5. Phase 2: Gebäude in id-Reihenfolge. Sie zielen auf die Gegnerpositionen NACH der Bewegung.
6. Level-up-Prüfung, Aufräumen (nur wenn etwas gestorben ist), `tick++`.

**Zielsuche:** `nearest_enemy` = kleinster quadrierter Abstand, bei Gleichstand kleinste id. `enemies_in_radius` liefert eine unspezifizierte Reihenfolge; Aufrufer dürfen nur kommutativ wirken (Flächenschaden).

**Saturation:** Alle wachsenden Werte (HP, Preise, EXP-Schwellen, Schaden, Erträge) saturieren bei `Fx.SAT = 2^40`; Reichweiten bei `Building.RANGE_CAP`. Promille-Faktoren in Daten müssen `< Fx.PERMILLE_MAX = 2^22` sein (harte Überlaufgrenze von `Fx.mulpermille`: 2^23). `SimWorld.data_error` prüft Pflichtfelder/Typen, Obergrenzen (z.B. Gegnerzahl, Kartenmaße) und die Überlaufgrenzen. `setup` loggt einen Fehler nur per `push_error` und baut die Welt trotzdem (Tests nutzen Grenzwerte); die Produktpfade gaten: `LockstepSession.host_start` bricht ab (`failed`, Rückgabe `false`), der Client lehnt den `start` ab, wenn die Daten ungültig sind oder sein Content-Hash nicht zum Hash des Hosts passt (#143). Solo-Daten prüft der Datentest bei jedem CI-Lauf.

**State-Hash** deckt zusätzlich Karte (`MapDef.fingerprint`: Maße, Basis, alle Straßenkacheln) und `Enemy.road_index` ab; so erkennt ein Resync abweichende Karten.

**Kartengenerierung:** gewichtetes A* (Heuristikgewicht `MapGen.H_WEIGHT`, Pfad nicht streng optimal, aber deterministisch) mit Zufallskosten über RNG-Stream `mapgen`. Fallback-Kreuzkarte wird nie stumm genutzt (`push_warning`, `MapDef.is_fallback`, Event `map_fallback` im ersten Tick).

## Konsequenzen
+ Eindeutige, testbare Reihenfolge; Änderungen daran sind Hash-brechend und brauchen ein neues Build-ID-Schema.
+ Kein int64-Überlauf im Endlos-Modus; Fehlkonfiguration wird laut.
- Daten mit extremen Faktoren/Beträgen werden abgelehnt bzw. gemeldet.

## Alternativen
Ein-Phasen-Tick (Gebäude vor Bewegung): einfacher, aber Türme träfen veraltete Positionen. Floats/Toleranzen: siehe ADR-0008.
