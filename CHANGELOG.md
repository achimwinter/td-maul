# Changelog

Alle spielerrelevanten Änderungen. Format: Keep a Changelog.

## [Unreleased]
- TD Maul (Wintermaul-Abgleich): neuer Gegnertyp Schwer (viele HP, langsam), Schadensart physisch/magisch (Rüstung wirkt nur auf physisch; Gift und Frost sind magisch), Turm-Tooltip zeigt Schadensart und Zielart, Turmdaten mit Kategorie und Fraktionsfeld (Fraktionen folgen). Annahmen in `docs/design/wintermaul_annahmen.md`.
- TD Maul (Koop-Bauzonen): Im Koop hat jeder Spieler einen eigenen, farbig markierten Bereich; gebaut, verkauft und kombiniert wird nur dort (sonst "Fremder Bereich"). Solo baut überall.
- TD Maul (Flieger): Jede 5. Welle fliegt: Flieger ignorieren Mauern, Türme und Felsen, fliegen Luftlinie über die Checkpoints zum Ziel, haben weniger HP, geben mehr Gold. Türme haben jetzt eine Zielart (nur Boden oder Boden und Luft, im Tooltip sichtbar): Einzelziel und Frost treffen Flieger, Fläche und Gift nicht.
- TD Maul (Karte): kleineres Feld (26x26) mit natürlichen Felsen (Mauern mit Engstellen und Brocken, pro Seed anders). Felsen sind unbebaubar und für Gegner undurchlaufbar; der Weg zum Ziel bleibt immer frei.
- TD Maul (Oekonomie): Gold je Kill steigt mit der Welle der Gegner, zusätzlich gibt es nach jeder abgeschlossenen Runde einen Rundenbonus (wächst mit der Welle). Werte in `rules.economy`.
- Intern (ADR-0019, Migration zu zwei Spielmodi): Pfade nach `sim_maul/` usw., `GameMode`/`SimBase`/`ModeRegistry`, Netz-Handshake mit Spielmodus (`PROTO` 2: alte Clients werden sauber abgelehnt, Spielversion muss auf beiden Seiten gleich sein).
- TD Maul (Meilenstein C, Zug-Mechanik): Jede Bauphase bekommst du 5 zufällige Türme als Handkarten, platzierst sie frei auf dem Feld und behältst genau einen (K); die anderen werden zu Steinen (reine Wegblocker, verkaufbar). Zwei gleiche Türme gleicher Stufe lassen sich zu Stufe+1 kombinieren (C). Neue Turmtypen Frost (Verlangsamung) und Gift (Schaden über Zeit), je drei Stufen; Gold kauft Steine für das Maze.
- TD Maul (Review-Fixes #4-#7): Bauen und Verkaufen nur noch in der Bauphase (sonst "Nur in der Bauphase"), schnellere Wegsuche (Vorschau und Bau teilen ein Ergebnis, Schnellpfad), Budget gegen Bau-Flut im Koop, strengere Snapshot-Prüfung, ungültige Spieldaten brechen den Start ab.
- TD Maul (Meilenstein A): Maze-Simulation. 40x40-Feld ohne feste Straße, Gegner laufen den kürzesten freien Weg von Spawn über drei Checkpoints zum Ziel; Türme (1x1) sind zugleich Wegblocker, ein Bau, der keinen Weg übrig lässt, wird abgelehnt. Gold je Spieler, gemeinsame Leben, Verkauf mit 50 % Erstattung, Wellen mit fünf Gegnertypen (normal, schnell, gepanzert, Schwarm, Boss alle 10 Wellen), HP exponentiell, Sieg bei Welle 50. Rogue-Mechaniken (Shop-Preissteigerung, Level-up, Upgrades, Hilfsgebäude) entfernt.
- TD Maul (Meilenstein B): Maze-UI im Browser spielbar. 40x40-Feld mit Start, nummerierten Checkpoints, Ziel und Sperrzonen; Bauen mit Geisterbild (rot mit Grund, grün mit Vorschau des neuen Wegs), Verkaufen per Auswahl, Pfad-Overlay (P), Weglänge im HUD, Bereit-Knopf (B, Bauphase endet, wenn alle bereit sind), Gold je Spieler, Sieg-Anzeige, Tutorial/Hilfe auf Mazing umgeschrieben. Rogue-Reste (Upgrade-/Level-up-/EXP-Texte und -Sounds) entfernt.

## [0.4.0] - 2026-12-01
- Projektgerüst, Pages-Deploy
- Sim-Kern (M1): Fixed-Point, RNG-Streams, Commands, Tick-Welt, Karte/Gegner/Wellen, Türme/Projektile, Determinismus-Tests
- Kernidee-Sim (M2): 100x100-Kartengenerator mit 4 Straßen, Wellen mit exponentieller HP, Shop mit exponentiellen Preisen, Türme (single/area), Hilfsgebäude, Upgrades, Level-up-Wahl
- Spielbar im Browser (M3), Koop mit Lockstep/WebRTC und Lobby (M4), neue Optik mit Atlas-Assets, Shadern und Theme (M5-1)
- Audio (M5-2): generierte SFX, Musik und Ambiente, Juice; i18n-Grundlage (de/en)
- Web-Export: eigene Ladeseite mit Fortschritt und Browser-Pruefung, Build-ID im Koop-Handshake, Dev-Dateien nicht mehr im Paket
