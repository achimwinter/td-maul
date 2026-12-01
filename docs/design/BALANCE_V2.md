# Balancing-Paket v2 (qa-engineer, per Experiment; PR #154)

Grundlage: `docs/balance/REPORT.md` (Baseline 2), `docs/design/BALANCE_V1.md`, `CORE_IDEA.md`. Nur Datenwerte in `game/data/rules.json` geändert. Kernidee unangetastet: nur HP wächst, EXP/Gold pro Tod konstant, Preise exponentiell, Level-up bietet EXP/s, Gold/s oder Schaden eines Turmtyps.

## 1. Ausgangslage (Baseline 2, 20 Seeds)
balanced Welle 67 (33,5 Min); towers_first/upgrade_heavy bei 81-82 %; random 75 %. Level-up-Ablation: Gold 66, Schaden 62/62, EXP/s 54 (Spanne 12, EXP/s eine Falle).

## 2. Erkenntnis zur Ablation
`--levelup=x,...` setzt `x` an die erste Stelle der Prioritätenliste; gewählt wird die erste Option der Liste unter den 3 angebotenen -> „zuerst“ = ~75 % aller Level-ups. Die Ablation misst „fast nur diese Option“.
- Ein reiner EXP/s-Run kauft vor allem mehr Level-ups, die wiederum EXP/s bringen: Rückkopplungskreis ohne direkten Verteidigungsnutzen. Betrag +3 -> +6 -> +10 bringt je nur ~+1 Welle.
- Wirksamer Hebel: Gold/s und Schaden absenken, nicht EXP/s anheben.
- Niedrigeres `exp_growth` (1200/1150) erzeugt mehr Level (50-66) und stärkt Schaden/Gold mehr als EXP/s (Spanne 5-8); höheres (1400/1500) staucht die Optionen zusammen.

## 3. Änderungen (alt -> neu)
| Feld | alt | neu | Wirkung (balanced, 10-20 Seeds) |
|---|---|---|---|
| `levels.exp_growth_permille` | 1300 | **1400** | 1200: Spanne 5; 1400: Gold 61, Schaden 59/58, EXP 57; 1500: 60/58/58/57. Level-Median ~33 -> ~25. |
| Level-up `gold_per_sec` | +4 | **+3** | Gold war stets der stärkste Pick. |
| Level-up `exp_per_sec` | +3 | **+4** | Kleiner Effekt (+1 Welle). |
| Level-up `dmg_single`/`dmg_area` | +20 % | **+12 %** | 15 %: Spanne 4; 12 %: Spanne 3. |
| `enemy.gold` (Kill-Gold) | 2 | **4** | Schließt die Lücke der reinen Turmstrategien (einziger Hebel, der nur sie stärkt; sie haben kaum Utilities). |

Abgelehnte/unwirksame Hebel (10 Seeds; Basis balanced 64, towers_first 54, upgrade_heavy 55, economy_first 61): `cost_growth` single/area 1130 (Lücke wächst: towers 52), Mine-`upgrade_growth` 1330/1400, Mine/EXP-`cost_growth` 1200, Turm-`upgrade_growth` 1250, `exp_base` 7/5, `upgrades.power_permille` 1300, `hp_growth` 1150 (nur kürzer). Kill-Gold 3: towers 86 %/upgrade 88 % (20 Seeds); 5: towers 58/upgrade 60; **4 gewählt** (20 Seeds: towers_first 86 %, upgrade_heavy 89 %).
`hp_growth_permille` (1140), `start_gold`, Preise, Shop-Dateien unverändert.

## 4. Endtabelle (20 Seeds 1000-1019, Limit 90 Min)
| Strategie | Welle med | min/max | Dauer med | % von balanced |
|---|---|---|---|---|
| balanced | 62 | 58/65 | 30,9 Min | 100 |
| eco_then_defense | 63 | 56/68 | 31,7 Min | 102 |
| area_heavy | 61 | 56/64 | 30,4 Min | 98 |
| economy_first | 61 | 55/63 | 30,4 Min | 98 |
| upgrade_heavy | 55 | 49/58 | 27,6 Min | 89 |
| towers_first | 53 | 48/56 | 26,6 Min | 85,5 |
| random | 46 | 5/57 | 23,1 Min | 74 |
Ablation (Option zuerst): Gold/s 60, Schaden Fläche 59, Schaden Einzel 58, EXP/s 57 (Spanne 3, vorher 12).
Ziele: Spanne <= 3 ✓; Turmstrategien >= 85 % ✓; balanced 28-36 Min (30,9) ✓, schwächste >= 24 Min (26,6) ✓; random <= 80 % (74) ✓; keine Strategie > 105 % (max 102) ✓.

## 5. Restrisiken
1. **Schadens-Rundung:** Basisschaden 5 und +12 % ergeben `5*1120/1000 = 5` -> der erste Schadens-Pick auf einen Basisturm wirkt nicht. Fix S1 (Rest-Akkumulator je Turm) -> siehe Folgearbeit.
2. EXP/s bleibt die schwächste Option (57 gegen 60) — strukturell; weiter anheben nur mit Kernidee-Erweiterung (Eco-Picks mit Welle skalieren).
3. `eco_then_defense` 102 % — nahe an dominant (im Rauschen von ±1 Welle).
4. Mediane auf 20 Seeds ±1 Welle; towers_first (85,5 %) knapp über der Marke.
5. Utility-Exploit (S5): `gold_gen` nach 20 Upgrades ~26 Gold/s, nach 30 ~180, nach 40 ~1566. Bots erreichen das nicht, ein Mensch eher.
6. Bots sind keine Menschen; Playtest fehlt. Level-Median ~25 (ein Level-up alle ~70 s): Spielgefühl ungeprüft.

## 6. PO-Fragen
1. **Kill-Gold 4 statt 2:** mit der Kernidee („constant number of exp and gold“) vereinbar? Ohne die Änderung bleiben towers_first/upgrade_heavy bei ~83-84 % von balanced.
2. Soll der erste Schadens-Pick sichtbar wirken (S1, wird umgesetzt)?
3. ~25 Level in einem 31-Minuten-Run akzeptabel?
4. Soll EXP/s mit der Welle skalieren (Kernidee-Erweiterung)?
