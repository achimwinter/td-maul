# ADR-0026: Hero Line Wars als eigener Spielmodus (Teams, Helden, keine Türme)

- **Status:** Accepted (Konzept; Umsetzung in Phasen H1-H5, alle Zahlen Platzhalter)
- **Datum:** 2026-12-14
- **Entscheider:** PO (Achim), Entwurf Claude

## Kontext
Der PO wünscht einen Modus nach Art der Warcraft-3-Karte Hero Line Wars (Backlog, `docs/design/HERO_LINE_WARS_ENTWURF.md`). Kernidee: `docs/design/CORE_IDEA_HERO_LINE_WARS.md`.

## Entscheidung
- **Eigener Modus** "hero_lines" nach ADR-0019 (`sim_hero/`, `view_hero/`, `ui_hero/`, `data/hero/`, eigener Content-Hash/Handshake).
- **Teams zu 2 Spielern, je Spieler eine Lane, Lanes führen zusammen.** Keine Türme, keine Wegsuche über Gebäude; Lane = fester Pfad.
- **Held je Spieler direkt gesteuert** (Commands: Bewegen, Fähigkeit, Kaufen/Senden, Verbessern), Level-ups, Wiederbelebung per Timer. Einheiten werden nur gesendet, verteidigen nie; Senden erhöht das Einkommen.
- **Spielende:** letztes verbliebenes Team, kein Zeitlimit. Bots als Team-Gegner/Mitspieler.
- Sim ganzzahlig und deterministisch; Netz/Lobby/Lockstep wiederverwendet. Phasen: H1 Sim headless (eine Lane, Held, Einheiten), H2 UI/Heldensteuerung, H3 Teams + Netz/Lobby, H4 Bots, H5 Balancing/Fähigkeiten.

## Konsequenzen
- Größter neuer Sim-Teil seit Maul (Einheitenkampf, Held, Einkommen); keine Wiederverwendung von `Pathing`/Türmen.
- Spielerzahl je Teamgröße in Web-Leistung messen.
- Offen für Entwurf/H1: Heldenliste (Klassen/Fähigkeiten), Lane-Geometrie (Zusammenführung), Einheiten- und Upgradetabellen, Basis-Leben.
