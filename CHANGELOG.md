# Changelog

Alle spielerrelevanten Änderungen. Format: Keep a Changelog.

## [Unreleased]
- TD Maul (Meilenstein B): Maze-UI im Browser spielbar. 40x40-Feld mit Start, nummerierten Checkpoints, Ziel und Sperrzonen; Bauen mit Geisterbild (rot mit Grund, grün mit Vorschau des neuen Wegs), Verkaufen per Auswahl, Pfad-Overlay (P), Weglänge im HUD, Bereit-Knopf (B, Bauphase endet, wenn alle bereit sind), Gold je Spieler, Sieg-Anzeige, Tutorial/Hilfe auf Mazing umgeschrieben. Rogue-Reste (Upgrade-/Level-up-/EXP-Texte und -Sounds) entfernt.

## [0.4.0] - 2026-12-01
- Projektgerüst, Pages-Deploy
- Sim-Kern (M1): Fixed-Point, RNG-Streams, Commands, Tick-Welt, Karte/Gegner/Wellen, Türme/Projektile, Determinismus-Tests
- Kernidee-Sim (M2): 100x100-Kartengenerator mit 4 Straßen, Wellen mit exponentieller HP, Shop mit exponentiellen Preisen, Türme (single/area), Hilfsgebäude, Upgrades, Level-up-Wahl
- Spielbar im Browser (M3), Koop mit Lockstep/WebRTC und Lobby (M4), neue Optik mit Atlas-Assets, Shadern und Theme (M5-1)
- Audio (M5-2): generierte SFX, Musik und Ambiente, Juice; i18n-Grundlage (de/en)
- Web-Export: eigene Ladeseite mit Fortschritt und Browser-Pruefung, Build-ID im Koop-Handshake, Dev-Dateien nicht mehr im Paket
