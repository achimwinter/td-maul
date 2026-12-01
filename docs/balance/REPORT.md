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


---
# Baseline 2 (qa-engineer, nach Bot-Überarbeitung #121/#138/#139, Balancing v1 + konstante Gegnerzahl)
20 Seeds (1000-1019), Limit 60 Min Sim-Zeit. Neue Runner-Schalter: `--bot=k=v`, `--set=levelup.<option_id>.amount=N` (Level-up-Ablation).

## Frühverluste waren ein Bot-Bug
Seed 1003 hat eine Straße mit nur 23 Kacheln; der alte Bot setzte alle Türme an die langen Straßen -> Todesspirale (Welle 8). Mit Straßenabdeckung je Straße: 0 von 120 Läufen strukturierter Strategien verlieren vor Welle 48. **Kein Design-Issue.**

## Messung
| Strategie | Welle med | min/max | Dauer med | Level | Gebäude | Erstes Leck (Welle) |
|---|---|---|---|---|---|---|
| balanced | 67 | 60/70 | 33,5 Min | 32 | 107 | 60 |
| eco_then_defense | 67 | 60/72 | 33,6 Min | 34 | 104 | 61 |
| area_heavy | 66 | 61/69 | 33,2 Min | 31 | 99 | 60 |
| economy_first | 62 | 57/65 | 31,2 Min | 37 | 134 | 56 |
| upgrade_heavy | 55 | 50/58 | 27,8 Min | 14 | 56 | 49 |
| towers_first | 54 | 48/58 | 27,3 Min | 14 | 53 | 48 |
| random | 50 | 6/62 | 25,2 Min | 33 | 99 | 3 |

## Bewertung gegen die Ziele
1. **Run-Länge 25-35 Min:** erfüllt (balanced 33,5, schwächste 27). Oberes Ende knapp; ein guter Mensch liegt wohl darüber.
2. **Druckphase:** Erstes Leck bis Game Over 6-8 Wellen (3-4 Min), vorher 2-3.
3. **Strategien:** balanced/eco_then_defense/area_heavy 98-100 %, economy_first 93 %; reine Turmstrategien (towers_first, upgrade_heavy) 81-82 % (Ziel >= 85 %). Flächenturm konkurrenzfähig.
4. **random klar schlechter:** 50 vs 67; 9 von 20 random-Läufen enden vor Welle 12; Überlebende 57-62 (85-90 %). Spätspiel-Entscheidungen differenzieren wenig, weil Eco dominiert.
5. **Ökonomie:** balanced gibt 215k Gold aus, economy_first 596k; Kill-Gold nur ~1 % (towers_first ~8 %).

## Level-up-Ablation (balanced, 20 Seeds, Option jeweils zuerst)
| Option zuerst | Welle med |
|---|---|
| Gold/s (+4) | 66 |
| Schaden Einzel (+20 %) | 62 |
| Schaden Fläche (+20 %) | 62 |
| EXP/s (+3) | 54 |
Basis-Mix: 67. Optionen weit außerhalb der Zielspanne (3 Wellen). **EXP/s ist praktisch eine Falle**, höherer Betrag hilft nicht (+6 -> 55, +10 -> 55). Gold +3 -> 65, Gold +2 -> 63, Schaden +30 % -> 65.

## hp_growth_permille (Limit 90 Min)
| Wert | balanced | towers_first | economy_first |
|---|---|---|---|
| 1130 | 73 | 59 | 67 |
| 1140 | 67 | 54 | 62 |
| 1150 | 61 | 49 | 57 |
Bei 1150: balanced 30,8 Min, schwächste Strategie 24,6 Min.

## Datenvorschläge an den game-designer (nicht umgesetzt)
1. EXP/s-Option aufwerten: Betrag allein hilft nicht -> (a) Level-up-Picks insgesamt stärker (Schaden +25-30 %), (b) `levels.exp_growth_permille` 1300 -> 1250, (c) Eco-Picks mit der Welle skalieren (S2, Kernidee-Erweiterung, PO). Ziel: EXP-Pick innerhalb ~4 Wellen von Gold.
2. Gold/s +4 -> +3, sobald Schadensoptionen stärker sind.
3. `hp_growth_permille` 1140 -> 1150, falls gute Menschen deutlich über den Bots liegen (wahrscheinlich).
4. Lücke der reinen Turmstrategien: entweder `cost_growth_permille` single/area 1150 -> 1130 ODER Mine-`upgrade_growth_permille` 1300 -> 1330; nur eine Änderung, vorher messen.
5. Utility-Upgrades als Exploit-Kandidat (Einkommen exponentiell); S5 (Stufendeckel/prozentuale Mindestwirkung) im Auge behalten.
6. PO-Frage Kill-Gold: konstant 2, ~1 % der Ausgaben, praktisch irrelevant. Gewollt?

## Offen
Bots sind keine Menschen; ein Playtest mit echten Spielern fehlt (Absolutwerte = untere Schranke).

---
# Baseline 3 (nach Balancing v2, PR #154)
20 Seeds (1000-1019), Limit 90 Min. Details und Begründung: `docs/design/BALANCE_V2.md`.

| Strategie | Welle med | min/max | Dauer med | Level | Gebäude | % von balanced |
|---|---|---|---|---|---|---|
| balanced | 62 | 58/65 | 30,9 Min | 25 | 101 | 100 |
| eco_then_defense | 63 | 56/68 | 31,7 Min | 26 | 96 | 102 |
| area_heavy | 61 | 56/64 | 30,4 Min | 24 | 89 | 98 |
| economy_first | 61 | 55/63 | 30,4 Min | 29 | 128 | 98 |
| upgrade_heavy | 55 | 49/58 | 27,6 Min | 12 | 65 | 89 |
| towers_first | 53 | 48/56 | 26,6 Min | 12 | 58 | 85,5 |
| random | 46 | 5/57 | 23,1 Min | 25 | 89 | 74 |
Level-up-Ablation: Gold/s 60, Schaden Fläche 59, Schaden Einzel 58, EXP/s 57 (Spanne 3). Alle fünf Zielkriterien erfüllt.
Datenänderungen v2: `enemy.gold` 2 -> 4, `levels.exp_growth_permille` 1300 -> 1400, Level-up Gold/s 4 -> 3, EXP/s 3 -> 4, Schaden 20 % -> 12 %.
Methodik: `--levelup=x` bevorzugt x bei ~75 % der Level-ups (misst „fast nur x“). Offen: S1 (Rundung erster Schadens-Pick), S5 (Utility-Deckel), Playtest.
