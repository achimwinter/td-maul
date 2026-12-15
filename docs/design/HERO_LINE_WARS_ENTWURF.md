# Entwurf: Hero Line Wars (Spielmodus, noch nicht freigegeben)

> Status: **Konzept entschieden und freigegeben (ADR-0026, `CORE_IDEA_HERO_LINE_WARS.md`)**, Stand 2026-12-14. Die Abschnitte "Kernidee (Vorschlag)" und "Technik-Skizze" sind der urspruengliche Entwurf und teils ueberholt (Sieg ueber Team-Leben, "3 gegen 3", Boards je Spieler wie Versus); es gelten die PO-Antworten unten und die Kernidee. Nichts hiervon ist implementiert.

## PO-Vorgaben (bestätigt)
- **Team gegen Team** (z. B. 2 gegen 2, 3 gegen 3).
- **Ein Held je Spieler, direkt gesteuert** (WC3-Stil).
- **Keine Türme.** Stattdessen nur **Verbesserungen** und **Level-ups des Helden**.

## Kernidee (Vorschlag)
Jeder Spieler hat eine **Lane** und einen **Helden**. Gold fließt laufend (Einkommen). Man gibt es für zwei Dinge aus:
1. **Einheiten kaufen und senden**: sie laufen über die Lane des Gegnerteams. Gesendete Einheiten erhöhen das eigene **Einkommen** (klassisches Line-Wars-Prinzip: Angriff = Wirtschaft).
2. **Verbesserungen**: Held-Fähigkeiten, Held-Ausrüstung, Upgrades der Einheitentypen (Teamweit oder je Spieler).

Der Held **kämpft auf der eigenen Lane gegen ankommende Einheiten**, sammelt XP/Level und ist die einzige Verteidigung. Kommt zu viel durch, verliert das Team **Leben**. Sieg: gegnerische Teamleben auf 0.

## Abgrenzung zu Maul/Versus
- Kein Mazing, keine Bauphase, keine Wegsuche über Türme. Lane = fester Pfad (einfacher als `Pathing`).
- Wiederverwendbar: Lockstep/Netz/Lobby, Fraktionen (als Einheiten- statt Turmpool?), Bots (`TdBot`-Idee), Boards je Spieler wie `VersusWorld`, Sim-Regeln (ganzzahlig, deterministisch über `run_seed`).
- Neu: Held (Bewegung/Fähigkeiten per Command), Einheiten-Sim mit Kampf Einheit gegen Held/Einheit, Einkommen, Team-Leben.

## Technik-Skizze
- Neuer `GameMode` "hero_lines", `sim_hero/`, `view_hero/`, `ui_hero/`, Daten `data/hero/` (Einheiten, Helden, Fähigkeiten, Upgrades).
- Commands: `MoveHero(x,y)`, `CastAbility(i, target)`, `BuyUnit(type, n)`/`Send`, `BuyUpgrade(id)`. Alles Ganzzahl, feste Tick-Reihenfolge.
- Held-Steuerung per Maus/Touch (Klick = Ziel), Fähigkeiten auf Tasten/Knöpfen.
- Aufwand grob: eigener Modus, größer als Versus V1; Phasen H1 Sim headless (1 Lane, Held, Einheiten), H2 UI/Held-Steuerung, H3 Teams + Netz/Lobby, H4 Bots, H5 Balancing/Fähigkeiten.

## PO-Antworten (2026-12-14) -> `CORE_IDEA_HERO_LINE_WARS.md`, ADR-0026
Teams zu 2, je Spieler eine Lane, Lanes führen am Ende zusammen; Wiederbelebung per Timer; Einheiten nur gesendet; Senden erhöht Einkommen; feste Helden wie WC3; Ende = letztes Team, kein Zeitlimit; Team gegen KI ja; Name passt.

## Noch offen (für H1)
Heldenliste und Fähigkeiten, Lane-Geometrie/Zusammenführung, Einheiten-/Upgradetabellen, Basis-Leben, Teamzahl (mehr als 2 Teams?).

Auch offen fuer H1 (Review PR #106): Ausscheide-Regel (Teambasis oder Leben je Spieler), wer in wessen Lane laeuft, ob Verbesserungen teamweit oder je Spieler gelten, ob Fraktionen als Einheitenpool dienen.
