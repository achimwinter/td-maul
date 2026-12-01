# Kernidee: TD Maul (Fork von TD Rogue) — Maze-TD à la "Maul TD" (Warcraft 3)

> Verbindlich für diesen Fork. Die Kernidee des Ursprungsspiels liegt als Archiv in `docs/design/CORE_IDEA_ROGUE_ARCHIV.md`.
> Entwurf des Auftraggebers (Claude) auf Basis "kooperatives Mazing wie Maul TD". PO darf alles ändern; Annahmen sind mit (A) markiert.

## Kern
Offene Bauflaeche, Gegner laufen von einem Spawn ueber feste Checkpoints zum Ziel. **Es gibt keine vorgegebene Strasse**: Spieler bauen Tuerme, die zugleich Wegblocker sind, und formen so ein langes Labyrinth ("Mazing"). Gegner nehmen immer den kuerzesten freien Weg; je laenger der Weg, desto laenger sind sie im Feuer.

## Feld
- (A) Kleine Karte (PO-Wunsch, Wert in `rules.map`, aktuell 26x26; urspruenglich 40x40), Spawn links oben, Ziel rechts unten, 3 Checkpoints (Reihenfolge Pflicht), Zonen um Spawn/Checkpoints/Ziel nicht bebaubar.
- **Natuerliche Felsen (PO-Wunsch):** seed-deterministisch generierte Felsmauern mit Luecken (Engstellen) und Brocken (`rules.map.rocks`, Stream `rocks`); unbebaubar und fuer Gegner undurchlaufbar, zeigen sich als Fels in der View (Ablehnungsgrund `rock`). Der Weg Spawn -> Checkpoints -> Ziel existiert immer (Generator entfernt sonst zuletzt erzeugte Formen). Fliegende Einheiten ignorieren sie.
- Ein Bau, der **keinen Weg** Spawn -> Checkpoints -> Ziel mehr uebrig laesst, wird abgelehnt.
- (A) Tuerme belegen 2x2 Felder (wie Maul TD) oder 1x1 — Entscheidung per ADR im ersten Meilenstein.

## Koop
- 1-4 Spieler (Lockstep-WebRTC wie bisher) auf **einem gemeinsamen Labyrinth**, gemeinsame Leben, **eigenes Gold** je Spieler, jeder baut (und verkauft/kombiniert) nur in seinem Baubereich (PO-Wunsch; `rules.map.areas.layout` = `stripes` oder `quadrants`, Zuordnung Bereich -> Spieler seed-/rosterbasiert gemischt, Ablehnungsgrund `area` = "Fremder Bereich"); Solo baut ueberall. Kooperation = die Bereiche zu einem durchgehenden Maze verbinden. Reicht der Platz nicht (`min_cells` je Spieler), wechselt das Layout, sonst gibt es keine Zonen.

## Wellen
- Bauphase (Timer, ueberspringbar wenn alle bereit) -> Wellenphase. Gegner kommen in einer Reihe aus dem Spawn.
- Gegnertypen: normal, schnell, gepanzert, Schwarm (viele schwache), **Luft** (ignoriert Maze, Tuerme und Felsen, fliegt Luftlinie ueber die Checkpoints; weniger HP, mehr Gold; jede 5. Welle, `rules.wave.air_every`), Boss alle 10 Wellen. HP waechst exponentiell.
- **Oekonomie (PO-Wunsch):** Gold je Kill steigt mit der Welle der Einheit (`rules.economy.kill_gold_growth_permille`, linear: Basis * (1000 + Wachstum * Welle) / 1000), zusaetzlich **Rundenbonus** an jeden Spieler nach jeder abgeschlossenen Welle (`round_bonus_base + round_bonus_per_wave * (Welle-1)`). Handtuerme bleiben gratis (ADR-0018). Alle Werte in den Daten, Werte (A) per Bot-Balancing.
- Gegner, die das Ziel erreichen: 1 Leben (Boss: mehr). Leben 0 => Niederlage; (A) Sieg bei Welle 50.

## Tuerme (Roguelike-Teil)
- **Zug-Mechanik (A):** Pro Bauphase erhaelt der Spieler 5 zufaellige Tier-1-Tuerme (Seed-deterministisch), platziert sie, **behaelt einen**, die anderen werden zu Steinen (bleiben als reine Wegblocker, verkaufbar).
- Kombinieren: 2 gleiche Tuerme gleicher Stufe -> Tier+1. Typen: Einzelziel, Flaechen, Verlangsamung, Gift (DoT), Gold-Bonus. **Zielart je Turm (PO-Wunsch, Daten `targets`):** `ground` (nur Boden, Standard) oder `both` (Boden und Luft); keine reinen Luft-Tuerme. Einzelziel und Verlangsamung treffen beide, Flaeche und Gift nur Boden.
- Verkaufen mit Teilerstattung (Maze umbauen erlaubt, solange ein Weg bleibt).

## Wintermaul-Abgleich (PO, Annahmen (A))
Gegnertypen inkl. `heavy`; Schadensart physisch/magisch, Ruestung nur auf physisch; Turm-Metadaten (Kategorie, Fraktionsfeld, Zielart); Sieg bei Welle 50. Details und bewusste Abweichungen (gemeinsames Maze statt eigener Felder, kein Holz): `docs/design/wintermaul_annahmen.md`.

## Roguelike-Meta
Nach jeder 10. Welle waehlt das Team 1 aus 3 Relikten (z.B. +Reichweite, +Gold je Kill, Start-Stein-Rabatt). Zufall immer ueber `RngStreams`.

## Technik (unveraendert)
Deterministische Sim (Fixed-Point, 20 Ticks/s), Godot Web-Export, GitHub Pages, WebRTC-Lockstep. Daten in `game/data/`.
