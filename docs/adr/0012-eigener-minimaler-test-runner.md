# ADR-0012: Eigener minimaler Test-Runner

- **Status:** Accepted
- **Datum:** 2026-11-30
- **Entscheider:** Achim (PO), Lead Architect

## Kontext
Die Sim braucht headless Unit- und Determinismus-Tests in CI (ADR-0004/0005). Zur Wahl standen GUT, gdUnit4 oder ein eigener Runner.

## Entscheidung
Eigener Runner (`game/tests/run_tests.gd`, Basisklasse `test_case.gd`): findet `test_*.gd`, führt `test_*`-Methoden aus, Exit-Code 1 bei Fehlern. Aufruf: `godot --headless --path game -s tests/run_tests.gd`.

## Konsequenzen
+ Keine Addon-Abhängigkeit/Versionskonflikte mit Godot 4.4, ~60 Zeilen, volle Kontrolle (z.B. Bot-Läufe).
- Weniger Features (keine Mocks, kein Editor-UI); bei Bedarf Wechsel auf GUT/gdUnit4 per neuer ADR.

## Alternativen
GUT, gdUnit4: mächtiger, aber Addon im Repo/Updates; derzeit nicht nötig.
