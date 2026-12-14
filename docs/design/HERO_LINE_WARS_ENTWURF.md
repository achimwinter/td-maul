# Entwurf: Hero Line Wars (Spielmodus, noch nicht freigegeben)

> Status: **Entwurf**, Stand 2026-12-14. Grundlage sind die PO-Antworten unten. Vor der Umsetzung: PO-Freigabe der offenen Fragen, danach `CORE_IDEA_HERO_LINE_WARS.md` und ADR (neuer Modus nach ADR-0019). Nichts hiervon ist implementiert.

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

## Offene Fragen an den PO
1. **Lanes:** Eine Lane je Spieler (Gegner sendet auf deine Lane) oder eine gemeinsame Lane je Team?
2. **Held-Tod:** Wiederbelebung nach Timer (WC3) oder permanent weg? Verliert man dabei Level/Gold?
3. **Einheiten:** Selbst gekaufte Einheiten dürfen nur gesendet werden, oder verteidigen sie auch (dann doch eine Art Türme)?
4. **Einkommen:** Kopplung "Senden erhöht Einkommen" wie klassisches Line Wars, ja/nein?
5. **Helden:** Auswahl aus festen Helden (Klassen/Fraktionen) oder ein Held mit Talentbaum? Anzahl für V1 (z. B. 3)?
6. **Level-Cap und Länge:** Wie lange soll ein Spiel dauern (z. B. 20-30 Minuten) und gibt es ein Zeitlimit?
7. **Koop gegen KI:** Soll der Modus zusätzlich Team gegen KI-Team erlauben (Bots)?
8. **Name/Menü:** Arbeitstitel "Hero Line Wars" ok oder eigener Name?
