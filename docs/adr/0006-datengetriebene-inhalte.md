# ADR-0006: Datengetriebene Inhalte

- **Status:** Accepted
- **Datum:** 2026-11-30
- **Entscheider:** Achim (PO), Lead Architect

## Kontext
Viele Türme, Gegner, Relikte und Wellen; Balancing soll ohne Codeänderung gehen.

## Entscheidung
Inhalte als Ressourcen/JSON in `game/data/`, geladen über `Registry`, validiert durch Tests. Verhalten über wiederverwendbare Effekt-/Modifikator-Bausteine.

## Konsequenzen
+ Schnelles Balancing, Mods/Erweiterung einfach, Rollen (Designer) arbeiten ohne Code.
- Schema muss gepflegt und validiert werden; zu mächtige Daten werden schnell zur Skriptsprache.

## Alternativen
Hardcodierte Klassen pro Turm/Gegner: einfacher am Anfang, skaliert schlecht.
