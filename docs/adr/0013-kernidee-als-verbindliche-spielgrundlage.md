# ADR-0013: CORE_IDEA.md als verbindliche Spielgrundlage

- **Status:** Accepted (ergänzt durch ADR-0019: gilt je Spielmodus)
- **Datum:** 2026-11-30
- **Entscheider:** Achim (PO)

## Kontext
Der PO hat die Kernidee in `CORE_IDEA.md` festgelegt: 100x100-Raster, Basis zufällig, mehrere zufällige nicht-benachbarte Straßen, Gegner 1 Kachel/s, nur HP wächst exponentiell, Shop mit exponentiellen Preisen, zwei Turmtypen, zwei Hilfsgebäude, Upgrades, Level-up mit Dreierwahl. Unser bisheriger Entwurf (verzweigte Run-Karte, feste JSON-Karte, Projektile, Siegbedingung) widerspricht in Teilen.

## Entscheidung
Die Kernidee ist maßgeblich. Der Entwurf wird angepasst: generierte statt feste Karte (seedbasiert, deterministisch), Endlos-Survival statt Level-Sieg, Hitscan statt Projektile, Sim-Rate 20 Ticks/s (1 Kachel/s = exakt 50/1000 Kachel pro Tick). Ergänzte Annahmen stehen in `docs/DESIGN.md`. Die Run-Karte/Meta-Progression aus dem ersten Entwurf entfällt; die Roguelike-Komponente ist die Level-up-Wahl.

## Konsequenzen
+ Klare, kleine Spielbasis; Sim bleibt deterministisch und datengetrieben (ADR-0004/0006/0008 unverändert gültig).
- Bestehender M1-Code (Waypoint-Karte, Projektile, Wellen-JSON) wird ersetzt bzw. entfernt. Erweiterungen der Kernidee brauchen PO-Freigabe.

## Alternativen
Eigene Spielidee beibehalten: widerspricht dem PO.

## Nachtrag (ADR-0019, 2026-12-01)
Mit der Zusammenlegung von TD Rogue und TD Maul in ein Repo gibt es **zwei verbindliche Kernideen**, je eine pro Spielmodus:
- **Maul:** `CORE_IDEA.md` (Maze-TD, kooperatives Mazing).
- **Rogue:** `docs/design/CORE_IDEA_ROGUE_ARCHIV.md` (100x100-Straßenkarte, Shop, Upgrades, Level-up). Der Text oben beschreibt diesen Modus; der Rogue-Modus wird in der Migration (PR 5) aus dem Tag `rogue-final` restauriert.
Abweichungen von der jeweiligen Kernidee brauchen weiterhin PO-Freigabe. Änderungen an einem Modus dürfen die Kernidee des anderen nicht berühren.
