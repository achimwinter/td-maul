# Balance-Report (qa-engineer, Stand: main nach #54/#60, `rules.json` unverändert)

Methode: `game/tools/bot_runner.gd` (nur Commands), max. 40 Min Sim-Zeit, 20 Seeds (1000-1019). Bots sind einfach -> Absolutwerte = untere Schranke, relative Unterschiede belastbarer.
Aufruf: `cd game && ~/tools/godot/godot --headless --path . -s tools/bot_runner.gd -- --seeds=20 --strategy=balanced [--set=wave.hp_growth_permille=1120] [--levelup=a,b,c,d]`

## Ergebnisse
| Strategie | Welle med | min/max | Dauer med | Level | Gebäude | Gold ausgegeben |
|---|---|---|---|---|---|---|
| balanced | 44,5 | 4/48 | 22 Min | 25 | 91 | 46,9k |
| upgrade_heavy | 42,5 | 4/44 | 21 Min | 15 | 43 | 18,4k |
| eco_then_defense | 42 | 4/46 | 21 Min | 25 | 76 | 52,8k |
| random | 41 | 2/45 | 20 Min | 26 | 59 | 36,2k |
| area_heavy | 40 | 4/43 | 20 Min | 21 | 38 | 12,0k |
| towers_first | 39,5 | 4/43 | 20 Min | 15 | 47 | 11,0k |
| economy_first | 27 | 4/30 | 14 Min | 26 | 61 | 38,7k |

## Bewertung
1. **Die Kurve ist eine Wand:** Zwischen erstem Basisschaden und Game Over median nur 2-3 Wellen (60-90 s); HP verdoppelt sich alle ~5 Wellen (1,15^5). Kein "spürbarer Druck" über die Run-Dauer.
2. **Entscheidungen zählen wenig:** Band Welle 39-45 eng, `random` nur ~3 Wellen hinter `balanced`; `economy_first` ist eine Falle (27). 94 % des ausgegebenen Golds stammen nicht aus Kills (~3k). 4-5x mehr Gold bringt nur ~5 Wellen.
3. **Level-up-Optionen ungleich attraktiv** (Ablation `balanced`, 10 Seeds, erste Priorität): Schaden Einzel 44 · Schaden Fläche 43 · +Gold/s 36 · +EXP/s 34 (auch mit +3/s nur 39,5/37). `dmg_area` ist durch Ganzzahl-Abschneiden entwertet: `3*1250/1000 = 3` -> erste Flächenschaden-Wahl bringt 0.
4. **Frühspiel-Varianz:** ~5 % der Seeds sind für jede Strategie vor Welle 7 verloren (50 Gold = 2 Einzeltürme, erste Einnahme nach 35-60 s, erste Welle 20 Gegner gleichzeitig, kurze Straße z.B. Seed 1017: 40 Kacheln).

## Szenarien (`--set`, balanced, Seeds 1000-1009, Basis 44,5)
| Änderung | Welle med | Dauer |
|---|---|---|
| `wave.hp_growth_permille` 1120 | 57 | 28 Min |
| `wave.hp_growth_permille` 1100 | 68 | 34 Min |
| `start_gold` 100 | 45 | |
| `wave.enemies_base` 3 | 45 | |
| Level-up Gold/EXP je +3 | 39,5 / 37 | |
-> Der HP-Exponent ist der alleinige Hebel für die Run-Länge; Start-Gold/Wellengröße wirken im Mittelspiel kaum.

## Empfehlungen an den game-designer (Priorität)
1. HP-Wachstum 1,15 -> 1,10..1,12; `extra_every_waves` 5 -> 3 (Gegnermasse, Flächenturm).
2. Eco-Level-ups skalieren lassen (z.B. +1 + Welle/10 oder +10 % Einkommen) — erfordert Sim-Änderung.
3. Upgrade-Preis-Effizienz: Preis x1,3 je Stufe, Wirkung nur x1,25 -> `upgrade_growth_permille` 1300 -> 1200 prüfen.
4. Schaden-Rundung beheben (Basis-Flächenschaden 3 -> 4 oder Mindestwirkung +1 des Bonus) — Letzteres Sim-Änderung.
5. Frühspiel entschärfen: `start_gold` 70-100 oder `first_tick` 200 -> 400, oder MapGen-Mindeststraßenlänge >= 50.
6. Kill-Gold nur ~6 % der Ausgaben — Änderung weicht von der Kernidee ("konstant") ab: **PO-Entscheidung nötig**.

## Exploit-Prüfung
Doppelausgabe, Bauen auf Straße/Basis/belegt/außerhalb, Preise strikt steigend, fehlgeschlagene Upgrades kosten nichts, Cooldown-Boden, Level-up-Queue-Flut, Vergangenheits-Commands: **sicher** (Tests in `game/tests/sim/test_exploits.gd`, `test_fuzz.gd`). Auffällig: Utility-Skalierung sehr stark (`gold_gen` 20 Upgrades = 26 Gold/s, 30 = 180, 40 = 1566); heute praktisch irrelevant, wird relevant bei Empfehlung 3.

## Risiken
Bots platzieren simpel (keine Chokepoints); nach jeder Änderung Runner neu laufen lassen (nightly `balance.yml`). Lange Läufe (HP 1,10) 1-2 Min/Spiel. `export_presets.cfg`: `tools/` und `tests/` im Web-Export (devops-release). Flächenturm-Balance schwer prüfbar (Gegner auf 4 Straßen verteilt).
