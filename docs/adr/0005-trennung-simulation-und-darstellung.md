# ADR-0005: Trennung Simulation und Darstellung

- **Status:** Accepted
- **Datum:** 2026-11-30
- **Entscheider:** Achim (PO), Lead Architect

## Kontext
Testbarkeit, Determinismus und Koop erfordern Logik ohne Engine-Abhängigkeiten.

## Entscheidung
`sim/` enthält reine Logik ohne Nodes/Szenen/Sound. `view/` und `ui/` lesen Sim-Zustand und schreiben nur über Commands. Regeln stehen in docs/MODULE.md.

## Konsequenzen
+ Headless-Tests, Bot-Balancing, Replays, austauschbare Optik.
- Zusätzliche Brücke (view) und etwas mehr Boilerplate; Entwickler dürfen keine Abkürzungen über Nodes nehmen.

## Alternativen
Logik in Nodes: schneller Start, aber nicht deterministisch testbar.
