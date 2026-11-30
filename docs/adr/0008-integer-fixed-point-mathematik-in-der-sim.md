# ADR-0008: Integer-/Fixed-Point-Mathematik in der Sim

- **Status:** Accepted
- **Datum:** 2026-11-30
- **Entscheider:** Achim (PO), Lead Architect

## Kontext
Floats können zwischen Browsern/Plattformen leicht abweichen und Lockstep desynchronisieren.

## Entscheidung
Sim-Positionen, Schaden, Zeiten sind Integer oder Fixed-Point (z.B. 1/1000 Einheiten). Floats nur in `view/`. Zufall nur über `RngStreams` mit eigenem Integer-PRNG.

## Konsequenzen
+ Reproduzierbar auf allen Plattformen.
- Etwas unbequemer Code, Hilfsklasse für Fixed-Point nötig, Wurzeln/Trigonometrie über Tabellen oder Integer-Algorithmen.

## Alternativen
Floats mit Toleranzen: fragil. Eigene Physik-Engine: unnötig.
