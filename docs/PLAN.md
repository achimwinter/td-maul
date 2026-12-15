# Entwicklungsplan

| Meilenstein | Inhalt | Ergebnis |
|---|---|---|
| **M0 Fundament** ✅ | Projekt, Export, Pages-Deploy | Live auf GitHub Pages |
| **M1 Sim-Basis** ✅ | Fixed-Point, RNG, Commands, Tick-Welt, Determinismus-Tests | Wiederverwendbarer Kern |
| **M2 Kernidee-Sim** ✅ | 100x100-Kartengenerator, Straßen, Wellen mit exponentieller HP, Shop, Türme (single/area), Hilfsgebäude, Upgrades, Level-up-Wahl, EXP/Gold | Vollständiges Spiel headless testbar (siehe `docs/DESIGN.md`) |
| **M3 Spielbar im Browser** ✅ | View-Brücke, Kamera (Zoom/Pan für 100x100), Bauen/Shop-UI, HUD, Level-up-Dialog, Game Over | Solo spielbar auf Pages |
| **M4 Koop** ✅ | WebRTC, Signaling (Copy/Paste), Lockstep, Hash-Check, Resync, Lobby | 2 Spieler zusammen |
| **M5 Look & Feel** ✅ | Art-Pass, Shader, Partikel, Licht, Audio, Juice | Visuell ansprechend |
| **M6 Balancing & Inhalt** (v1/v2 ✅) | Bot-Balancing, weitere Turm-/Utility-/Level-up-Typen (Kernidee erweitern nur nach PO-Freigabe) | Wiederspielwert |
| **M7 Release** (CI/Export/v0.4.0 ✅, Relay/PWA offen) | Room-Code-Relay, Performance (Web), Touch, PWA | Öffentliche Version |
| **M8 Stabilisierung & Polish** | Bugfixing aus Playtests (Koop zu zweit), Tutorial/Onboarding, Barrierefreiheit, Lokalisierung, Feinschliff | Release-Kandidat 1.0 |

## Fork TD Maul (Maze-TD, `CORE_IDEA.md`)
| Meilenstein | Inhalt | Stand |
|---|---|---|
| **A Maze-Sim** ✅ | Maze-Feld (anfangs 40x40, seit D2 26x26), Checkpoints, Flowfield-Wegsuche, Build/Sell-Commands, Gold je Spieler, gemeinsame Leben, Wellen-Typen, Bot, Tests (ADR-0016) | gemergt |
| **B Maze-UI/View** ✅ | Feld/Zonen/Checkpoints zeichnen, Bauen mit Geisterbild + Ablehnungsgrund, Verkaufen, Pfad-Overlay, Bereit-Command, HUD, Sieg/Game Over, Tutorial neu (ADR-0017) | gemergt |
| **C Roguelike-Türme** | Turmtypen ✅; Zug-Mechanik/Kombinieren (ADR-0018) durch Kaufmodell + Upgrades ersetzt (ADR-0022); Relikte ✅ | gemergt |
| **D Koop-Feinschliff, Luft, Balancing** | Ökonomie (Kill-Gold wächst, Rundenbonus; #32), kleine Karte 26x26 mit Felsen (#33), Flieger/Zielart (#34), Koop-Bauzonen (#41), Wintermaul-Abgleich (#43) ✅; Balancing mit dem PO offen | gemergt, Balancing offen |
| **E Fraktionen** ✅ | Elfen/Menschen/Orks/Untote: eigene Turmarten + Spezialeffekte, Gold-Faktoren, Kaufpool je Fraktion, Wahl Solo (Menü) und Koop (Lobby/Handshake), Balancing-Kurzlauf (ADR-0020, #46-#48) | gemergt, Feintuning mit dem PO offen |

## Migration: zwei Spielmodi (ADR-0019, `docs/MIGRATION_ZWEI_MODI.md`)
| PR | Inhalt | Stand |
|---|---|---|
| 1 | Docs, Tag `rogue-final`, zwei Kernideen | gemergt (#14) |
| 2 | Maul-Pfade nach `sim_maul/`, `data/maul/` usw. | gemergt (#16) |
| 3 | `GameMode`/`SimBase`/`ModeRegistry` | gemergt (#18) |
| 4 | Handshake `mode`, Content-Hash je Modus, `PROTO` +1 | gemergt (#20) |
| (Fix) | Review #21/#22: Registry-Isolation, modus-neutraler Runner/Main (`ModeController`) | gemergt (#27) |
| 5 | Rogue restauriert (`sim_rogue/` ... `tests/rogue/`), `RogueMode`, `--mode` im Testrunner | gemergt (#28) |
| 6 | Moduswahl im Menü, Modus in Codes/Lobby, Prefs je Modus | gemergt (#29) |
| 7 | CI je Modus (Tests + Spielstart-Smoke), Browser-Smoke je Modus, Bundle-Messung, `balance.yml` je Modus | gemergt (#30) |
| 8 | Repo-Name/Pages-URL (nur mit PO-Freigabe) | offen |

## Versus (Wettbewerb, ADR-0025, `docs/design/WETTBEWERB_ENTWURF.md`)
| Phase | Inhalt | Stand |
|---|---|---|
| V0 | Kernidee `CORE_IDEA_VERSUS.md` + ADR-0025 | PO-freigegeben |
| V1 | `VersusWorld` mit Boards, Wellenuhr, Wertung, Tests (Bot folgt in V3) | gemergt: Sim headless, noch kein Menüpunkt |
| V2 | Mini-Ansichten aller Boards, Menü/Lobby (inkl. Bots), Netz | gemergt (Bots: Maze-Bot) |
| V3 | Bot-Stufen easy/normal/hard (Daten), `tools/versus_runner.gd`, Bericht `docs/design/BALANCE_VERSUS.md` | umgesetzt, Menue-/Lobby-Wahl der Stufe umgesetzt |
| V4 | Relikte je Spieler, Polish | Relikte umgesetzt, Polish/Balancing offen |
| V5 | Senden (Gegner auf fremde Felder) | später |

## Hero Line Wars (ADR-0026, `docs/design/HERO_LINE_WARS_VORSCHLAEGE.md`)
| Phase | Inhalt | Stand |
|---|---|---|
| H1 | Sim headless (`sim_hero/`, `HeroMode`, Daten `data/hero/`, Tests `tests/hero/`) | umgesetzt |
| H2 | UI/Heldensteuerung (View, HUD, Menüeintrag, Solo gegen Computergegner) | umgesetzt (Solo, kein Koop/Lobby) |
| H3 | Teams + Netz/Lobby, Heldenwahl, Sim-Bots (`HeroBot`) | umgesetzt (Loopback-Tests; echter 2-Browser-Test offen) |
| H4 | Bots | offen |
| H5 | Balancing/Fähigkeiten, bis 3 Teams messen | offen |

## Backlog (ungeplant, PO-Wünsche)
- **Hero Line Wars** (Warcraft-3-Custom-Map): Umsetzung gewünscht, Zeitpunkt offen. Konzept entschieden: `CORE_IDEA_HERO_LINE_WARS.md`, ADR-0026, Entwurf `HERO_LINE_WARS_ENTWURF.md`; Phasen H1-H5 (Tabelle oben). Vorschläge für die offenen Punkte (Helden, Lane, Tabellen): `HERO_LINE_WARS_VORSCHLAEGE.md`.

## Reihenfolge-Prinzip
Koop (M4) kommt erst nach einem spielbaren Solo-Spiel, aber die Command-Architektur gilt ab M1, damit nichts umgebaut werden muss.

## Definition of Done pro Feature
Sim-Logik hat Test, ist datengetrieben, läuft im Web-Export, CI grün.
