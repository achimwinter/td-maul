# Entwicklungsplan

| Meilenstein | Inhalt | Ergebnis |
|---|---|---|
| **M0 Fundament** ✅ | Projekt, Export, Pages-Deploy | Live auf GitHub Pages |
| **M1 Sim-Basis** ✅ | Fixed-Point, RNG, Commands, Tick-Welt, Determinismus-Tests | Wiederverwendbarer Kern |
| **M2 Kernidee-Sim** ✅ | 100x100-Kartengenerator, Straßen, Wellen mit exponentieller HP, Shop, Türme (single/area), Hilfsgebäude, Upgrades, Level-up-Wahl, EXP/Gold | Vollständiges Spiel headless testbar (siehe `docs/DESIGN.md`) |
| **M3 Spielbar im Browser** ✅ | View-Brücke, Kamera (Zoom/Pan für 100x100), Bauen/Shop-UI, HUD, Level-up-Dialog, Game Over | Solo spielbar auf Pages |
| **M4 Koop** ✅ | WebRTC, Signaling (Copy/Paste), Lockstep, Hash-Check, Resync, Lobby | 2 Spieler zusammen |
| **M5 Look & Feel** ✅ | Art-Pass, Shader, Partikel, Licht, Audio, Juice | Visuell ansprechend |
| **M6 Balancing & Inhalt** (v1 ✅, Bots/v2 offen) | Bot-Balancing, weitere Turm-/Utility-/Level-up-Typen (Kernidee erweitern nur nach PO-Freigabe) | Wiederspielwert |
| **M7 Release** (CI/Export/v0.4.0 ✅, Relay/PWA offen) | Room-Code-Relay, Performance (Web), Touch, PWA | Öffentliche Version |
| **M8 Stabilisierung & Polish** | Bugfixing aus Playtests (Koop zu zweit), Tutorial/Onboarding, Barrierefreiheit, Lokalisierung, Feinschliff | Release-Kandidat 1.0 |

## Reihenfolge-Prinzip
Koop (M4) kommt erst nach einem spielbaren Solo-Spiel, aber die Command-Architektur gilt ab M1, damit nichts umgebaut werden muss.

## Definition of Done pro Feature
Sim-Logik hat Test, ist datengetrieben, läuft im Web-Export, CI grün.
