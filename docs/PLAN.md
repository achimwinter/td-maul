# Entwicklungsplan

| Meilenstein | Inhalt | Module | Ergebnis |
|---|---|---|---|
| **M0 Fundament** ✅ | Projekt, Export, Pages-Deploy | – | Live auf GitHub Pages |
| **M1 Sim-Kern** ✅ | SimWorld-Tick, Grid, Pfad, 1 Gegner, 1 Turm, Projektil, Commands, Determinismus-Test | core, sim | Headless-Sim läuft, Test grün |
| **M2 Spielbares Level** | View/Sprites, Bauen per Maus, Wellen, Gold, Leben, HUD | view, ui, sim/economy | Ein Level solo spielbar |
| **M3 Inhalt & Daten** | Datengetriebene Türme (5), Gegner (6), Status-Effekte, Upgrades | data, sim/* | Abwechslungsreiche Level |
| **M4 Roguelike-Loop** | Run-Karte, Drafts, Relikte, Boss, Run-Ende, Savegame | roguelike, core/Save | Kompletter Solo-Run |
| **M5 Koop** | Transport, Signaling (Copy/Paste), Lockstep, Hash-Check, Resync, Lobby | net, ui | 2 Spieler spielen zusammen |
| **M6 Look & Feel** | Art-Pass, Shader, Partikel, Licht, Audio, Juice, Tutorials | assets, view | Visuell ansprechend |
| **M7 Meta & Balancing** | Meta-Progression, Ascensions, Balancing-Tools, Telemetrie-frei | roguelike, tests | Wiederspielwert |
| **M8 Release** | Room-Code-Relay, Performance, Mobile-Touch, PWA, Itch/Pages | net, devops | Öffentliche Version |

## Reihenfolge-Prinzip
Koop (M5) kommt erst nach einem funktionierenden Solo-Loop, aber die Command-Architektur gilt ab M1, damit nichts umgebaut werden muss.

## Definition of Done pro Feature
Sim-Logik hat Test, ist datengetrieben, läuft im Web-Export, CI grün.
