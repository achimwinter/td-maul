# Kernidee: TD Maul Hero Line Wars

> Verbindlich für den Modus "Hero Line Wars" (ADR-0026), PO-Antworten vom 2026-12-14. Umsetzungsdetails: `docs/design/HERO_LINE_WARS_ENTWURF.md`. Abweichungen nur nach PO-Freigabe. Alle Zahlen sind Platzhalter.

## Kern
**Teams zu je 2 Spielern**, mehrere Teams gegeneinander (Team gegen Team, bis nur noch ein Team übrig ist). **Jeder Spieler hat eine eigene Lane**; die Lanes **führen am Ende zusammen** (zum gemeinsamen Teil vor der Teambasis). **Keine Türme.** Jeder Spieler steuert **einen Helden direkt** (wie in Warcraft 3).

## Spielablauf
- Gold kommt laufend als **Einkommen**. **Gesendete Einheiten erhöhen das eigene Einkommen** (Angriff = Wirtschaft).
- Ausgaben: **Einheiten kaufen**, die **nur gesendet** werden (sie verteidigen nie), und **Verbesserungen** (Held-Fähigkeiten/-Ausrüstung, Einheiten-Upgrades).
- Der Held verteidigt die eigene Lane gegen ankommende Einheiten, sammelt XP und steigt im Level auf (**Level-ups**).
- **Held-Tod:** Wiederbelebung nach einem Timer.
- Helden: feste Helden **wie in WC3** (eigene Klassen mit Fähigkeiten).

## Ende
Ein Team scheidet aus, wenn seine Basis/Leben aufgebraucht sind. **Das Spiel läuft, bis keine anderen Teams mehr übrig sind** (kein Zeitlimit).

## Bots
**Team gegen KI-Team** ist vorgesehen (Bots als Mitspieler/Gegner wie in Versus).

## Technik
Eigener Spielmodus (`GameMode` "hero_lines", ADR-0019/ADR-0026), eigener Menüpunkt, deterministischer Lockstep, Ganzzahl-Sim über `Game.run_seed`.
