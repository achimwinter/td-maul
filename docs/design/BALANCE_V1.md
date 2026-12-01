# Balancing-Paket v1 (game-designer)

Grundlage: `docs/balance/REPORT.md` (Bots, 20 Seeds, balanced Welle 44,5 / 22 Min), `CORE_IDEA.md` (verbindlich).
Geändert wurden **nur Daten**: `game/data/rules.json`, `game/data/shop/{area,gold_gen,exp_gen}.json`. `single.json` bleibt unverändert (Preise 20/23/26 und Werte 5/10 bleiben, das spart Teständerungen).
**Status: nicht gemessen.** Ich habe keine Shell; alle "Erwartungen" sind Modellrechnung aus den Report-Zahlen. Der Auftraggeber misst mit `bot_runner.gd` nach (Abschnitt "Szenarien").

## 1. Zielbild
- Mediane Run-Länge bei `balanced` **25-35 Min = Welle 50-70** (Intervall bleibt 30 s). Danach Druck über mehrere Wellen, keine Wand.
- Alle Strategien (`balanced`, `eco_then_defense`, `upgrade_heavy`, `area_heavy`, `towers_first`, `economy_first`) innerhalb ca. 85 % der Wellen von `balanced`; `random` mindestens 10 Wellen dahinter.
- Level-up-Optionen: gewählte Option "zählt" in ähnlicher Größenordnung (Ziel Ablation: alle vier innerhalb ~3 Wellen).
- Frühspiel: Verlust vor Welle 8 unter 1 % der Seeds.
- Kernidee unangetastet: nur HP wächst exponentiell, Kill-Gold/EXP konstant (2/1), Preise exponentiell, zwei Türme, zwei Utilities, Level-up 1 aus 3.

## 2. Modell hinter den Zahlen
Die Report-Szenarien zeigen: Verteidigungskapazität D (HP, die pro Sekunde und Straße gekillt werden müssen) ist fast flach über der Zeit: balanced bricht bei HP ~5000 (g 1,15, Welle 44), ~6400 (g 1,12, Welle 57), ~6500 (g 1,10, Welle 68). Ursache: Turmpreise wachsen exponentiell (x1,15 je Kauf), also bringt 4-5x Gold nur ~+30 % Türme. Run-Länge = ln(D/10)/ln(g) Wellen. Mit D = 6000-8000 und g = 1,12 ergibt das Welle 55-59 (27-30 Min). Gegnerzahl pro Welle ändert den Durchsatz-Bedarf nicht (Abstand fix 1 s = 1 Kachel), sondern nur den Leak-Schaden bei Versagen. Das ist der Grund, die Gegnerzahl moderat zu halten und stattdessen Basis-HP zu erhöhen.

## 3. Änderungen (alt -> neu, Begründung)
| Datei / Feld | alt | neu | Begründung |
|---|---|---|---|
| `wave.hp_growth_permille` | 1150 | **1120** | Alleiniger Hebel der Run-Länge (Report: 1120 -> Welle 57 / 28 Min). Ich bleibe bei 1120 statt 1100, weil die übrigen Änderungen D leicht anheben und 1100 (34 Min) die Obergrenze sprengen könnte. |
| `base_hp` | 25 | **50** | Wand -> Druck: Bei 25 HP reichen 1-2 Fehlwellen. 50 HP geben ~3-5 Wellen (1,5-2,5 Min) zwischen erstem Leak und Game Over. Kernidee schreibt nur "1 Schaden pro Mob" vor, nicht die Basis-HP. |
| `wave.enemies_base` | 5 | **3** | Erste Wellen: 12 statt 20 Gegner gleichzeitig (Frühspiel-Varianz). |
| `wave.extra_every_waves` | 5 | **4** | Gegner je Straße: Welle 0-3: 3, Welle 20: 8, Welle 40: 13, Welle 60: 18 (alt: 5/9/13/17). Früher sanfter, ab Welle ~16 ein wenig mehr Masse (mehr Kill-Gold/EXP, längerer Gegnerstrom). 3 (Report-Vorschlag) wäre bei Fehlwellen eine härtere Wand. |
| `wave.first_tick` | 200 (10 s) | **400** (20 s) | Zeit für 3 Türme + erste Mine vor Welle 1; Gegner brauchen ohnehin >= 40 s bis zur Basis. |
| `start_gold` | 50 | **70** | 70 = genau 3 Einzeltürme (20+23+26 = 69) statt 2. 100 war laut Report im Median wirkungslos, aber es soll die ~5 % Frühverlierer retten; 70 bleibt eine echte Entscheidung (3. Turm oder Mine #1 + 1 Turm). |
| Level-up `gold_per_sec` | +1 | **+4** | Report: +1 -> 36, +3 -> 39,5 gegen Schaden 44. Wirkung pro Pick war ~+1,75 Wellen je +1/s extrapoliert; +4 liegt nahe dem Schadens-Pick. Früh gewählt ersetzt +4 grob 4 Minen (~120+ Gold), spät sind es ~10 % Einkommen: gewollte "früh Eco, spät Schaden"-Dynamik. |
| Level-up `exp_per_sec` | +1 | **+3** | EXP-Pick ist indirekt (mehr Level = mehr Picks), daher etwas kleiner als Gold. Stufenbedarf 10 x 1,3^n begrenzt die Rückkopplung (Level 25 braucht 5400 EXP). |
| Level-up `dmg_single`/`dmg_area` | +25 % (250/10) | **+20 %** (200/10) | Additiv gestapelt: 18 Picks = +450 % (5,5x) war der Grund für den Vorsprung der Schadens-Option. +20 % senkt das auf 4,6x und passt zu Basisschaden 5: `5*200/1000 = 1` exakt, ohne Abschneiden (Teilfix der Rundung für beide Türme, solange Basis 5). |
| `shop/area.json` damage | 3 | **5** | `3*1250/1000 = 3` entwertete die erste Flächen-Wahl. Basis 5 + 20 % = exakt +1. |
| `shop/area.json` radius | 1500 | **2000** | Gegner laufen 1 Kachel/s im Abstand 1 Kachel (Spawn-Gap 1 s). Radius 1,5 trifft im Strom 3 Ziele, Radius 2,0 trifft 5. Dps/Gold im vollen Strom: Fläche 5x5/40 = 0,62 gegen Einzel 10/20 = 0,50 (+25 %); gegen Einzelziel nur 5 dps -> Fläche gewinnt gegen dichte Ströme, Einzel gegen Lücken/Nachzügler und ist billig. Alt: 3x3/40 = 0,23 (nie sinnvoll). Range-Upgrades (+10 %) erhöhen den Radius mit; ab ~5 Upgrades (3,2) trifft sie 7 Ziele. |
| `shop/exp_gen.json` amount | 1 | **2** | 40 Gold für 0,5 EXP/s war reine Falle (Level 10 braucht 106 EXP). Jetzt 1 EXP/s (entspricht ca. 1/3 eines EXP-Level-up-Picks). |
| `gold_gen`/`exp_gen` cost_growth | 1200 | **1150** | Utilities skalieren wie Türme. 1200 machte die n-te Mine teurer als der n-te Turm und bestrafte `economy_first`/`eco_then_defense`; 94 % des Golds kommen aus Utilities, ein steilerer Preis dort drückt D in Eco-Builds. |
| `upgrades.*`, `upgrade_growth_permille` (1300) | - | **unverändert** | Report-Vorschlag 1200 **abgelehnt**: Utility-Upgrade gibt x1,25 Ertrag je Stufe. Bei Preis x1,2 wäre die Amortisationszeit fallend -> exponentielles Einkommen je Gebäude (Exploit-Kandidat). Bei 1300 steigt die Amortisationszeit um ~4 % je Stufe (Mine: 40 s bei Stufe 1, ~120 s bei Stufe 12, ~280 s bei Stufe 25) = nicht explosiv. Auch Türme: Upgrade 15 Gold für +2,5 dps (6 G/dps) schlägt Turm #15 (141 G / 10 dps = 14 G/dps) erst spät, d.h. natürlicher Übergang "Türme früh, Upgrades spät". |
| `levels.*`, `interval_ticks`, `spawn_gap_ticks`, `hp0`, `enemy.*`, Einzelturm | - | unverändert | Siehe oben; Kill-Gold nicht anfassen (Kernidee). |

## 4. Erwartung (Hypothese, `balanced` Median, Gold-Mittel nach Report)
Annahme D wächst durch Eco-Buffs/Utility-Preise um 10-30 % gegenüber alt (D alt ~5000), Rundung/Flächenturm +10 %.
| Strategie | alt Welle / Min | erwartet Welle | erwartet Min | Kommentar |
|---|---|---|---|---|
| balanced | 44,5 / 22 | 54-60 | 27-30 | Zielband |
| eco_then_defense | 42 / 21 | 52-58 | 26-29 | profitiert von billigeren Utilities, EXP +4/s früh |
| upgrade_heavy | 42,5 / 21 | 50-56 | 25-28 | |
| area_heavy | 40 / 20 | 52-58 | 26-29 | Fläche jetzt konkurrenzfähig (alt strukturell 2x schlechter pro Gold) |
| towers_first | 39,5 / 20 | 49-55 | 25-27 | |
| economy_first | 27 / 14 | 42-50 | 21-25 | Bot kauft nie um und pausiert beim teuersten Eintrag; ob "keine Falle" voll erreicht wird, ist unsicher (siehe Risiken) |
| random | 41 / 20 | 40-46 | 20-23 | Unterschied wächst durch +20 %-Picks nur begrenzt: Verfehlen des Ziels "deutlich schlechter" ist möglich |
Druckphase (erster Leak bis Game Over): 3-5 Wellen (alt 2-3).
Gegner je Welle bei Welle 55: 3 + 13 = 16 je Straße = 64; Kill-Gold ~130/Welle = 4,3 Gold/s (~10 % der Einnahmen, alt ~6 %).

## 5. Risiken
1. **Kein Messwert.** Werte sind begründet, nicht verifiziert; Run-Länge kann außerhalb 25-35 Min liegen. Korrektur nur über `hp_growth_permille` (1100 / 1110 / 1130).
2. Frühe Gold-Picks sind stark (+4 Gold/s auf Level 2 = 5 Minuten x 4 = 1200 Gold). Möglicher Snowball-Pick, daher Szenario S3.
3. `random` nicht stark genug zurück, da Zufall nur die Level-up-Wahl und Bau-Ratios betrifft. Hebel wären stärker spezialisierende Picks (dmg 25 %) -> Konflikt mit Eco-Parität. Entscheidung nach Messung.
4. Flächenturm: Treffer pro Schuss hängen an Straßengeometrie (Kurven bündeln, Abstand ist genau 1 Kachel im Strom); ohne Chokepoint-Bots schwer messbar. Wenn Fläche dominiert: damage 5 -> 4 (Rundung dann wieder 4*1,2=4,8->4 schlecht) oder radius 2000 -> 1800 (4 Ziele) oder cost 40 -> 50.
5. Basis-HP 50 macht frühe Leaks billig: ein Spieler kann die ersten ~5 Wellen ignorieren (Eco-Opening wird stärker, gewollt für `economy_first`).
6. `economy_first`-Bot ist teilweise ein Bot-Artefakt (kein Umschalten; `decide()` bricht beim ersten unbezahlbaren Eintrag ab und spart auf den teuersten Utility-Kauf). Siehe Vorschlag B3.
7. Utility-Upgrades starten mit "+1 Minimum": 2 -> 3 (+50 %), amortisiert in 40 s. Bleibt unverändert, ist aber der stärkste frühe Hebel.

## 6. Tests, die an die geänderten Werte gekoppelt sind
Alle ohne Code-Wert-Anpassung unten laufen weiter.
| Test | Stelle | Annahme alt | neu |
|---|---|---|---|
| `tests/sim/test_shop_towers.gd` | `test_buy_places_building_and_charges` (Z. 38), `test_invalid_purchases_rejected` (Z. 48, 53), `test_buy_command_serializes` (Z. 128) | Gold 50 -> 30 nach Kauf | Start 70: Gold 70 / 50 (besser `rules["start_gold"] - 20`) |
| `tests/sim/test_shop_towers.gd` | `test_area_tower_hits_group` (Z. 94-95) | hp 97 (Schaden 3) | 95; Prüfen, dass `far` (Index 3, Abstand ~3 Kacheln) mit Radius 2,0 weiter 100 behält |
| `tests/sim/test_shop_towers.gd` | `test_utilities_generate_after_cooldown` (Z. 121) | `exp == 1` | `exp == 2` (exp_gen amount 2); Gold +2 bleibt |
| `tests/sim/test_waves.gd` | `test_enemy_reaches_base_and_hurts` (Z. 32) | `base_hp == 24` | 49 (besser `rules["base_hp"] - 1`) |
| `tests/sim/test_waves.gd` | `test_wave_spawns_per_road_at_edge` (Z. 43) | `w.run(200 + 1)` | `first_tick + 1` = 401 (aus Regeln lesen) |
| `tests/sim/test_waves.gd` | `test_hp_grows_exponentially` | hp(0)=10, hp(1)=11, hp(30) > 3 x hp(10) | **bleibt gültig** (10*1120/1000 = 11) |
| `tests/sim/test_upgrades_levelup.gd` | `test_choose_each_option_effect` (Z. 91, 94) | `exp_per_sec == 1`, `damage_permille("area") == 1250` | 3 und 1200 |
| `tests/sim/test_upgrades_levelup.gd` | `test_data_driven_shop_and_levelup` (Z. 172, 176) | `levelup_value("dmg_single") == 25`, 1250 | 20 und 1200 |
| `tests/sim/test_exploits.gd` | `test_levelup_queue_flood_is_consistent` (Z. 90) | Summe aus exp+gold+dmg/250 == n (alle Beträge 1 bzw. 250) | Gewichtet: `exp_per_sec/3 + gold_per_sec/4 + dmg_single/200 + dmg_area/200 == n` (oder Beträge aus `rules` lesen) |
| `tests/sim/test_full_game.gd` | `test_bot_actually_plays` | Level >= 2, Welle >= 3 nach 5 Min | sollte halten (10 Wellen ab Tick 400, exp_gen 2); sonst Bot-Zeiten prüfen |
| `tests/sim/test_upgrades_levelup.gd` | `test_price_of_does_not_mutate` (area 40), `test_upgrade_power_and_price_growth` (single 5->6, 15, 19), `test_utility_upgrades` (gold_gen 20, amount 3), `test_level_up_creates_three_distinct_options` (exp_needed 13) | - | **unverändert gültig** |
| `tests/sim/test_shop_towers.gd` | `test_prices_rise_exponentially` (20/23/26/40), `test_tower_period_equals_cooldown`, `test_utility_period_equals_cooldown` (Gold-gen Abstand 40) | - | **unverändert gültig** |
| `tests/sim/test_data_validation.gd` | alle | - | Alle Felder ganzzahlig, Pflichtfelder vorhanden, `cooldown >= min_cooldown`: besteht (nicht ausgeführt, nur gelesen) |
Netz-/Snapshot-/Fuzz-/Spatial-Tests nutzen relative Werte bzw. überschreiben `first_tick`/`base_hp`/`start_gold`; keine Kopplung gefunden.
Docs: `docs/DESIGN.md` (Annahmen 2, 3, 6) habe ich angepasst.

## 7. Sim-Änderungsvorschläge (für den gameplay-engineer, nicht umgesetzt)
- **S1 Schaden-Rundung / Mindestwirkung.** `tower.gd` Zeile 33: `var p := world.damage_permille(mode); var dmg := damage * p / 1000; if p > 1000: dmg = maxi(dmg, damage + 1)`. Alternativ kaufmännisch runden `(damage * p + 500) / 1000`. Heute sind die Daten so gewählt (Basis 5, +20 %), dass es für den ersten Pick exakt aufgeht; nach Upgrades (6, 7, 8 ...) wird weiter abgeschnitten (6 x 1,2 = 7,2 -> 7).
- **S2 Eco-Level-ups skalieren.** Optionales Feld je Option, z.B. `"per_wave_permille": 50`: Wirkung = `amount * (1000 + wave * per_wave_permille) / 1000` zum Zeitpunkt der Wahl (Anzeige in `levelup_value()` mit aktueller Welle). Wirkung: früh +4, bei Welle 30 +10. Damit können Eco-Picks im Spätspiel mit Schaden-Picks mithalten, ohne die Kernidee ("+X pro Sekunde") zu verlassen. Daten dann: `gold_per_sec` amount 3, `per_wave_permille` 60-100.
- **S3 MapGen-Mindestlänge.** Jede Straße >= 50 Kacheln (Re-Roll mit nächstem RNG-Zug, deterministisch). Entfernt kurze Karten (Seed 1017: 40 Kacheln) als Frühverlust-Ursache.
- **S4 Bot-Verbesserung (qa-engineer).** `decide()` soll bei unbezahlbarem Eintrag den nächstbilligeren der Ziel-Gewichte kaufen oder `economy_first` ab Welle X umschalten, sonst bleibt "economy_first" ein Bot-Artefakt; zusätzlich ein Bot mit Chokepoint-Platzierung für den Flächenturm.
- **S5 (optional) Utility-Upgrade ohne +1-Mindestwirkung** (Prozent-Mindestwirkung) oder Stufen-Deckel; nur falls Messung zeigt, dass frühe Mine-Upgrades den Eco-Build dominieren.

## 8. Offene PO-Fragen
1. **Kill-Gold** (Report-Empfehlung 6) bleibt konstant 2/1. Nur ~6-10 % des Golds stammen aus Kills. Soll Kill-Gold mit der Welle wachsen (widerspricht "konstante EXP/Gold")? Alternative innerhalb der Kernidee: mehr Gegner je Welle (`extra_every_waves` niedriger).
2. **Basis-HP 50** statt 25: akzeptabel? (Kernidee schweigt dazu.)
3. Sollen Eco-Level-ups mit der Welle skalieren (S2)? Sie bleiben formal "+X pro Sekunde", aber X wird dynamisch.
4. Gewünschte Spielzeit-Ziel von 25-35 Min bestätigen? Ein Intervall von 30 s ist unverändert.

## 9. Szenarien zum Nachrechnen
Basisaufruf (Daten wie jetzt im Branch), je Szenario 20 Seeds, `--max-minutes=60`:
`cd game && ~/tools/godot/godot --headless --path . -s tools/bot_runner.gd -- --seeds=20 --strategy=all --max-minutes=60 [--set=...]`
Hinweis: `--set` kann nur skalare Pfade setzen (`wave.x`, `base_hp`, `area.radius`, ...), **nicht** die Array-Einträge `levelup.options[i].amount`. Level-up-Alternativen (S3) daher durch temporäres Ändern von `rules.json` oder Erweiterung des Runners.

| # | Zweck | `--set` / Änderung |
|---|---|---|
| S0 | Ist-Zustand v1 (Referenz, alle Strategien) | keine |
| S1 | Run-Länge justieren, falls S0 balanced < 25 oder > 35 Min | `--set=wave.hp_growth_permille=1100` und separat `=1140`; gewünscht: balanced median 50-70 Wellen |
| S2 | Flächenturm: Dominanz/Nutzlosigkeit, nur `area_heavy` und `balanced` | `--strategy=area_heavy,balanced --set=area.radius=1500` gegen `area.radius=2500` und `area.damage=4` |
| S3 | Level-up-Parität (Ablation wie im Report, Prioritätenliste je 1 Option zuerst): `--levelup=gold_per_sec,dmg_single,dmg_area,exp_per_sec` und `--levelup=exp_per_sec,...` usw. mit rules.json-Varianten: (a) gold 3 / exp 2 / dmg 200, (b) gold 6 / exp 4 / dmg 200, (c) gold 4 / exp 3 / dmg 150 | Gewünscht: alle vier Prioritäten innerhalb ~3 Wellen |
| S4 | Frühspiel: Anteil Läufe, die vor Welle 8 enden, 40 Seeds (`--seeds=40`), balanced + towers_first | Basis; Vergleich `--set=start_gold=50,wave.first_tick=200,wave.enemies_base=5,base_hp=25` (Altwerte) |
| S5 | Druckphase: `first_leak` bis Game Over | `--set=base_hp=30` gegen `=80` |

## Messung (Auftraggeber, nach Merge mit main inkl. #37/#39; Bot-Runner, 8 Seeds 1000-1007, Limit 60 Min)
| Strategie | Welle med | min/max | Dauer med | Level | Gebäude |
|---|---|---|---|---|---|
| random | 65 | 57/67 | 33 Min | 35 | 118 |
| area_heavy | 62 | 52/65 | 31 Min | 28 | 60 |
| balanced | 61 | 55/62 | 31 Min | 30 | 119 |
| eco_then_defense | 61 | 52/63 | 30 Min | 31 | 112 |
| upgrade_heavy | 55 | 10/56 | 28 Min | 16 | 49 |
| towers_first | 52 | 10/53 | 26 Min | 16 | 53 |
| economy_first | 48 | 42/49 | 24 Min | 34 | 112 |
Vorher (Report): balanced 44,5 (22 Min), economy_first 27.

**Bewertung:** Run-Länge im Ziel (Median 24-33 Min, vorher 14-22). `economy_first` ist keine Falle mehr (48 statt 27, Eco kommt spät aber stark). Flächenturm ist konkurrenzfähig (62). **Offen:** (1) `towers_first`/`upgrade_heavy` haben je einen Seed mit Frühverlust (Welle 10) -> Frühspiel noch nicht robust bzw. Bot spart auf Unbezahlbares (S4). (2) `random` ist der beste Bot -> die Bots platzieren schlecht/gleichförmig oder die Entscheidungen zählen immer noch zu wenig; vor weiterem Balancing den Bot verbessern (qa-engineer). (3) Sim-Vorschläge S1 (Rundung Schadensbonus), S2 (Eco-Level-ups skalieren), S3 (Mindest-Straßenlänge) stehen aus; PO-Fragen zu Kill-Gold und Basis-HP 50 offen.

## Korrektur: konstante Gegnerzahl (Review #111, Kernidee)
Die Kernidee sagt "for now only HP increases exponentially each wave". Die wachsende Gegnerzahl (`extra_every_waves`) war eine eigene Annahme und widerspricht ihr -> entfernt: `extra_every_waves = 0` (keine Zusatzgegner), `enemies_base = 5` je Straße, `hp_growth_permille = 1140`.
Messung (6 Seeds, Limit 60 Min): balanced Welle 62 (31 Min), eco_then_defense 62, area_heavy 61, economy_first 49. Run-Länge ~30 Min bleibt erhalten. Der Flächenturm profitiert weniger von Gegnermasse; sein Wert hängt jetzt am Clustering durch den Spawn-Abstand.
