# Balancing-Kurzlauf je Fraktion (Kaufmodell ADR-0022, Upgrade-Pfade ADR-0023, Meisterstufen/Schwierigkeit ADR-0024; Issues #66, #76, #87-#89)

Stand: 2026-12-01. **Alle Werte sind Annahmen (A) und Platzhalter**, zu bestaetigen mit dem PO.

## Schwierigkeit anheben (ADR-0024, Issue #89)
PO-Feedback: die Schwierigkeit soll steigen. Ziel (laut Auftrag): guter Bot (Maze) solo im Mittel Welle 38-46 von 50, Siege <= 25 %; Zufalls-Bot frueh (Welle 15-25); 4 Spieler pro Kopf etwa so schwer wie Solo.

| Wert | vorher | nachher | Begruendung |
|---|---|---|---|
| `wave.hp_growth_permille` | 1140 | 1170 | Hauptstellschraube: Maze-Bot solo Welle 50 (Siege) -> Welle ca. 42 |
| `wave.hp_per_player_permille` | 300 | 400 | 4 Spieler pro Kopf etwas zu leicht (Maze-Bot Welle 43,5 vs. 41,8 solo) |
| Geschwindigkeit normal / fast / armored / swarm / boss / air / heavy | 1000 / 2000 / 800 / 1200 / 600 / 1500 / 700 | 1200 / 2400 / 960 / 1440 / 720 / 1800 / 840 | +20 % (weniger Zeit im Turmradius); weitet den Abstand Maze- zu Zufalls-Bot |
| Ruestung armored / heavy | 400 / 100 | 600 / 300 | schwache Treffer (Zufalls-Bot, niedrige Stufen) verpuffen; magische Tuerme umgehen sie |
| Boss-HP (`hp_permille`) | 15000 | 24000 | Boss-Wellen (10/20/30/40/50) als Haertetest |
| Flieger-HP (`hp_permille`) | 500 | 1000 | Luftwellen (5/15/25/35/45) waren die leichteste Welle; nicht mehr schwaecher als normale Gegner |
| `start_gold`, Kill-Gold, Rundenbonus, `air_every`, `boss_every` | - | unveraendert | Wirtschaft nicht gekuerzt, damit Meisterstufen (Gold-Senke) erreichbar bleiben |

Messung: Maze-/Zufalls-Bot, 3 Seeds (1000-1002), 90 Min, Karte 26x26. Vor-/Nach-Sweep (Elfen solo, nur `hp_growth_permille`): 1140 -> Welle 50 (3/3 Siege); 1150 -> 50 (1 Sieg); 1170 -> 45; 1190 -> 40; 1210 -> 36 (Zufalls-Bot 39 / 35 / 31 / 25). Reines HP-Wachstum drueckt beide Bots fast gleich; erst Geschwindigkeit/Ruestung/Boss/Flieger weiten den Abstand (Elfen solo: 1160 mit Paket -> Maze 45, Zufall 25).

### Ergebnis nachher (Spielwerte), Maze-/Zufalls-Bot, 3 Seeds
| Fraktion | Spieler | Maze: Welle med (min-max) | Siege | Zufall: Welle med (min-max) | Verlust Flieger-Wellen (Maze, Summe) |
|---|---|---|---|---|---|
| Elfen | 1 | 42 (42-45) | 0/3 | 25 (25-25) | 25 |
| Menschen | 1 | 40 (38-40) | 0/3 | 5 (5-21) | 27 |
| Orks | 1 | 41 (40-45) | 0/3 | 25 (15-31) | 23 |
| Untote | 1 | 44 (39-45) | 0/3 | 25 (25-35) | 29 |
| Elfen | 4 | 45 (43-45) | 0/3 | 39 (35-39) | 161 |
| Menschen | 4 | 40 (39-40) | 0/3 | 32 (28-39) | 68 |
| Orks | 4 | 45 (45-45) | 0/3 | 35 (30-39) | 33 |
| Untote | 4 | 44 (43-45) | 0/3 | 40 (40-42) | 141 |

Mittel Maze-Bot solo 41,8 (Soll 38-46, keine Siege = unter 25 %), 4 Spieler 43,5. Zufalls-Bot solo Median 25 (Ziel 15-25; Menschen-Ausreisser Welle 5 mit einem Seed, vorher 7). **Nicht erreicht:** Zufalls-Bot im Koop (4 Spieler) kommt bis Welle 32-40, weil vier Spieler vier Mal so viel Gold zufaellig ausgeben; Zufalls-Bots sind dort kein Massstab. Kein Fraktions-Ausreisser: Maze-Bot 40-44 solo. Orks/Untote-Flugabwehr unveraendert (Verluste in Flieger-Wellen 23-29 ueber 3 Seeds; Tod in Luftwelle 45 kommt vor, gewollt als Haertetest); die Verluste im Koop (Elfen 161, Untote 141) zeigen, dass Luftwellen dort ueber das Spielende entscheiden: Kandidat fuer eine Luft-Anpassung nach PO-Playtest. Der Bot nutzt Meisterstufen praktisch nie (er verbessert die niedrigste Stufe zuerst, Freischaltung Welle 18+/Kills); menschliche Spieler mit Meisterstufen sind staerker als der Bot: Werte eher zu leicht als zu schwer einschaetzen.

## Meisterstufen 6-8 (ADR-0024, Issue #87)
Pro Pfad drei Stufen, Kosten 4,0 / 5,8 / 8,5 x Kaufpreis plus EW-Untergrenze (Grenze 0,95 / 0,90 / 0,85, Schaden wird im Generator auf EW-Gewinn je Gold ca. 0,55 / 0,50 / 0,45 des Neukaufs kalibriert). Freischaltung Stufe 6/7/8: Welle 18/26/34 und Kills mit dem Turm 12/30/60 (Einzelturm; Flaeche x1,6, Slow x0,4, Spezial x0,8). Gesamtkosten bis Stufe 8 etwa 480-2300 Gold je Turm (Mittel ca. 1300; Neukauf 20-45). EW relativ zu Stufe 5: Stufe 8 etwa 1,5-4,6x, jedes Upgrade <= 0,95 des Neukaufs je Gold (Test `test_upgrade_balance`). Volle Tabelle: `godot --headless --path game -s tools/upgrade_report.gd`.

## Kosten-Balance der Upgrades (G1/G3)
**Kennzahl Effektwert (EW)** (`game/tools/tower_value.gd`, Spiegel im Generator): effektiver Schaden/s inkl. Streuung/Kette, Gift, Rüstungsdurchschlag, Luftfaehigkeit (x1,2) und Luftbonus, Hinrichtung, Kopfgeld, Reichweite; Slow zaehlt als Unterstuetzung (40 EW je 100 % bei voller Abdeckung). **EW-Gewinn je Gold** eines Upgrades wird mit dem EW je Gold des Neukaufs (Stufe 1 desselben Typs) verglichen (relativ: 1,00 = gleich effizient).

Regel (Test `test_upgrade_balance`): Upgrade <= 1,00 des Neukaufs (Generator-Ziel 0,90 / 0,85 / 0,80 / 0,75 fuer Stufe 2-5), Gesamtwert je Gold ebenfalls <= 1,00, Untergrenze 0,15 (keine Fallen), Cooldown nie unter 50 % von Stufe 1, Kosten je Pfadstufe steigen mind. um 20 %.

| | Stufe 3 alt (linear) | Stufe 3 neu (Pfad) | Stufe 4 neu | Stufe 5 neu |
|---|---|---|---|---|
| EW relativ zu Stufe 1 (Mittel 16 Typen) | 18,0x | 3,1x | 4,8x | 7,4x |
| Gesamtgold relativ zum Kaufpreis | 11,5x | 4,1x | 6,7x | 10,7x |
| EW-Gewinn je Gold des letzten Upgrades (rel. Neukauf) | 1,79 | 0,57 | 0,63 | 0,60 |
| EW je Gesamtgold (rel. Neukauf) | 1,56 | 0,75 | 0,71 | 0,67 |

Alt: Stufe 3 war effizienter als ein Neukauf (ca. 18x Wirkung fuer 11,5x Gold, Feuerrate halbiert); neu ist jedes Upgrade schwaecher pro Gold als ein neuer Turm. Bewusste "Teuer"-Ausnahmen: Pfad B kostet x1,1; Stufe-5-Spezialpfade (Flammenschleuder, Pestwolke u.a.) werden vom Generator ueber die EW-Grenze teurer. Kosten-Faktoren: 1,0 / 1,1 / 1,5 / 2,2 / 3,3 x Kaufpreis (Stufe 1-5), Daten in `tools/data/gen_faction_towers.py`. Volle Tabelle (alle Typen/Pfade): `godot --headless --path game -s tools/upgrade_report.gd`.

Pfade je Turm (Auswahl der Unterschiede): Elfen-Waldlaeufer A Windpfeil (Feuerrate, Kette) / B Falkenauge (Reichweite, Luftbonus); Menschen-Armbrust A Repetier (Feuerrate) / B Balliste (Einzelziel-Spezialist); Frostturm A Ewiges Eis (Slow-Staerke) / B Frostbrand (Gift/Schaden); Orks-Axt B Wurfspeere und Elfen-Prisma B Himmelsprisma (greifen ab Stufe 3 auch Luft an), Sternenregen B, Kanone B, Katapult B, Kessel B (ab Stufe 4 Luft).

## Messung
Bot (`game/tools/bot.gd`: kaufen, platzieren, verbessern, verkaufen; Pfadwahl alternierend nach Turm-id, deterministisch), alle Slots dieselbe Fraktion, Spielkarte 26x26 mit Felsen, 3 Seeds (1000-1002) je Strategie, Limit 90 Min Sim-Zeit. Aufruf: `cd game && ~/tools/godot/godot --headless --path . -s tools/bot_runner.gd -- --seeds=3 --strategy=maze,random --faction=all --max-minutes=90 --set=players=1|4 --md=out.md` (je Block ca. 6 Min). Spalte "Limit" = Spiele am Zeitlimit; "Gold vor Welle" = Median des Gold-Bestands vor Wellenstart (Gesamt / letztes Drittel); "Flieger" = in Flieger-Wellen verlorene Leben (Summe).

### Aenderungen G3
| Wert | vorher | nachher | Begruendung |
|---|---|---|---|
| Upgrade-Preise/Stufen | 3 Stufen, 2,5x/8x | 5 Stufen, Pfade, Faktoren 1,1/1,5/2,2/3,3 | siehe oben |
| Orks-Flugabwehr | Trommel Luftbonus 0 / Reichweite 3,5, Totem Schaden 5, Luftbonus 0 | Trommel Reichweite 3,8 + Luftbonus 30 %, Totem Schaden 6, Reichweite 3,8, Luftbonus 30 %; Axt-Pfad B Wurfspeere (Luft ab Stufe 3); Trommel-/Totem-Pfade mit hohem Luftbonus | Orks verloren solo ca. 30 Leben in Flieger-Wellen (Bot) |
| Untote-Flugabwehr | Geist Schaden 4, Luftbonus 0 | Schaden 5, Reichweite 4,2, Cooldown 9, Luftbonus 50 %, Pfade bis 120 % | nach den Upgrade-Aenderungen 31 Leben Verlust in Flieger-Wellen (solo, Maze-Bot) |
| `wave.hp_per_player_permille` (neu, optional) | - | 300 (= +30 % HP je Zusatzspieler, 4 Spieler: x1,9) | 4 Spieler hatten viermal so viel Gold bei gleichen Gegnern; saubere Datenregel (Roster steht vor Tick 0, kein neuer Zustand) |
| `start_gold`, `hp_growth_permille`, Kill-Gold, Rundenbonus | 120 / 1140 | unveraendert | Maze-Bot gewinnt weiter knapp, Zufalls-Bot verliert teils |

## Ergebnis Solo (1 Spieler), Stand G3 (vor ADR-0024)
| Fraktion | Strategie | Seeds | Welle med | min | max | Kills med | Leben med | Tuerme med | Weglaenge med | Siege | Limit erreicht | Gold vor Welle med | Gold letztes Drittel med | Verlust in Flieger-Wellen |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| elves | maze | 3 | 50 | 50 | 50 | 520 | 25 | 148 | 230 | 3 | 0 | 26 | 36 | 7 |
| elves | random | 3 | 46 | 45 | 50 | 443 | 0 | 222 | 110 | 1 | 0 | 5 | 4 | 40 |
| humans | maze | 3 | 50 | 50 | 50 | 520 | 30 | 147 | 218 | 2 | 1 | 24 | 30 | 8 |
| humans | random | 3 | 46 | 7 | 46 | 443 | 0 | 220 | 122 | 0 | 0 | 4 | 5 | 44 |
| orcs | maze | 3 | 50 | 50 | 50 | 521 | 30 | 148 | 210 | 3 | 0 | 25 | 34 | 6 |
| orcs | random | 3 | 50 | 50 | 50 | 499 | 0 | 243 | 146 | 1 | 0 | 5 | 6 | 37 |
| undead | maze | 3 | 50 | 50 | 50 | 516 | 26 | 148 | 218 | 2 | 1 | 24 | 40 | 14 |
| undead | random | 3 | 50 | 48 | 50 | 496 | 0 | 256 | 156 | 1 | 0 | 5 | 7 | 25 |

## Ergebnis Koop (4 Spieler), Stand G3 (vor ADR-0024, +30 % HP je Zusatzspieler)
| Fraktion | Strategie | Seeds | Welle med | min | max | Kills med | Leben med | Tuerme med | Weglaenge med | Siege | Limit erreicht | Gold vor Welle med | Gold letztes Drittel med | Verlust in Flieger-Wellen |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| elves | maze | 3 | 50 | 50 | 50 | 519 | 28 | 232 | 336 | 3 | 0 | 24 | 34 | 7 |
| elves | random | 3 | 50 | 50 | 50 | 517 | 22 | 326 | 132 | 3 | 0 | 7 | 12 | 1 |
| humans | maze | 3 | 50 | 50 | 50 | 513 | 22 | 233 | 292 | 3 | 0 | 25 | 121 | 17 |
| humans | random | 3 | 50 | 50 | 50 | 517 | 23 | 344 | 160 | 3 | 0 | 8 | 11 | 6 |
| orcs | maze | 3 | 50 | 50 | 50 | 521 | 30 | 216 | 290 | 3 | 0 | 25 | 231 | 0 |
| orcs | random | 3 | 50 | 50 | 50 | 505 | 10 | 320 | 120 | 3 | 0 | 8 | 15 | 13 |
| undead | maze | 3 | 50 | 50 | 50 | 521 | 30 | 220 | 286 | 3 | 0 | 28 | 208 | 0 |
| undead | random | 3 | 50 | 50 | 50 | 520 | 25 | 337 | 140 | 3 | 0 | 9 | 19 | 0 |

## Lesart
- **Kein Fraktions-Ausreisser:** Der Maze-Bot gewinnt solo in allen vier Fraktionen (Menschen/Untote je eine Seed am Limit), die Zufalls-Bots verlieren teils (Elfen/Menschen/Orks/Untote 1/0/1/1 Siege von 3): das Band bleibt (vorher 2/2/0/2). Verlust in Flieger-Wellen (Maze-Bot) 6-14 Leben ueber 3 Seeds, Orks 6 (vorher 30), Untote 14 (zwischenzeitlich 23-31, daher der Geist-Buff).
- **Upgrades:** Mit 3,1x-7,4x EW statt 18x wirkt Gold stärker über viele Türme (Bot kauft 148 Türme solo); das Gleichgewicht blieb mit unveraendertem `hp_growth_permille`, die Upgrades sind nicht mehr der dominante Hebel. Der Bot verbessert die niedrigste Stufe zuerst und nutzt Pfade nur abwechselnd (kein Plan, Pfadstrategie bleibt dem Spieler).
- **Koop:** mit +30 % je Zusatzspieler verlieren Zufalls-Bots Leben (Orks 10, Elfen 22, Menschen 23); Maze-Bots gewinnen weiter (22-30 Leben). Ohne die Regel (vorher) gab es kaum Verluste. Gold-Bestand letztes Drittel bei Menschen/Orks/Untoten (Maze) hoch (120-230): der Bot spart auf Stufe 5.
- Alle Zahlen sind **Platzhalter (A)**; der Bot nutzt Fraktionsspezialitaeten und Pfade nicht gezielt, gemischte Fraktionen sind nicht gemessen.

---
# Vorher (Stand F3, ADR-0022, 3 Stufen ohne Pfade)
## Ergebnis Solo (1 Spieler), vorher
| Fraktion | Strategie | Seeds | Welle med | min | max | Kills med | Leben med | Tuerme med | Weglaenge med | Siege | Limit erreicht | Gold vor Welle med | Gold letztes Drittel med | Verlust in Flieger-Wellen |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| elves | maze | 3 | 50 | 50 | 50 | 521 | 30 | 148 | 224 | 3 | 0 | 36 | 58 | 0 |
| elves | random | 3 | 50 | 45 | 50 | 511 | 16 | 245 | 150 | 2 | 0 | 6 | 6 | 30 |
| humans | maze | 3 | 50 | 50 | 50 | 520 | 30 | 145 | 218 | 2 | 1 | 46 | 131 | 3 |
| humans | random | 3 | 50 | 7 | 50 | 499 | 4 | 256 | 138 | 2 | 0 | 4 | 5 | 33 |
| orcs | maze | 3 | 50 | 50 | 50 | 511 | 20 | 148 | 222 | 3 | 0 | 42 | 88 | 30 |
| orcs | random | 3 | 49 | 25 | 49 | 489 | 0 | 232 | 128 | 0 | 0 | 5 | 5 | 54 |
| undead | maze | 3 | 50 | 50 | 50 | 518 | 27 | 148 | 222 | 3 | 0 | 39 | 66 | 8 |
| undead | random | 3 | 50 | 45 | 50 | 504 | 9 | 226 | 184 | 2 | 0 | 4 | 6 | 47 |

## Ergebnis Koop (4 Spieler), vorher
| Fraktion | Strategie | Seeds | Welle med | min | max | Kills med | Leben med | Tuerme med | Weglaenge med | Siege | Limit erreicht | Gold vor Welle med | Gold letztes Drittel med | Verlust in Flieger-Wellen |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| elves | maze | 3 | 50 | 50 | 50 | 521 | 30 | 227 | 306 | 3 | 0 | 30 | 81 | 0 |
| elves | random | 3 | 50 | 50 | 50 | 521 | 30 | 349 | 118 | 3 | 0 | 9 | 18 | 0 |
| humans | maze | 3 | 50 | 50 | 50 | 521 | 30 | 232 | 310 | 3 | 0 | 38 | 68 | 0 |
| humans | random | 3 | 50 | 50 | 50 | 521 | 30 | 356 | 142 | 3 | 0 | 10 | 21 | 0 |
| orcs | maze | 3 | 50 | 50 | 50 | 521 | 30 | 232 | 276 | 3 | 0 | 31 | 134 | 0 |
| orcs | random | 3 | 50 | 50 | 50 | 518 | 23 | 340 | 128 | 3 | 0 | 10 | 16 | 10 |
| undead | maze | 3 | 50 | 50 | 50 | 521 | 30 | 230 | 316 | 3 | 0 | 43 | 93 | 0 |
| undead | random | 3 | 50 | 50 | 50 | 521 | 30 | 359 | 126 | 3 | 0 | 12 | 26 | 0 |

## Lesart (vorher)
- Der Maze-Bot gewinnt in allen Fraktionen (Humans eine Seed am 90-Min-Limit), der Zufalls-Bot verliert teils (Orks 0 Siege solo): das Band ist sinnvoll, der Sieg ist nicht geschenkt. 4 Spieler haben vier Mal so viel Gold bei gleichen Gegnern und gewinnen fast immer (Gegnerstaerke skaliert nicht mit der Spielerzahl, offene Frage an den PO).
- **Flieger:** Jede Fraktion hat jetzt zwei Luftziel-Typen. Solo verliert der Maze-Bot bei Elfen/Menschen 0-3 Leben in Flieger-Wellen, bei Untoten 8, bei **Orks 30** (Kriegstrommel + Totem sind als Flugabwehr die schwaechsten): offener Feinschliff (Orks-Luftbonus erhoehen oder Totem-Schaden), kein Fraktionswert wurde in diesem Lauf angepasst. Test `test_every_faction_handles_air_waves_and_spends_gold` sichert nur Mindestwerte (Flieger-Welle erreicht, <= 3 Leben verloren, Gold-Bestand < 400).
- **Ungenutztes Gold:** Median vor dem Wellenstart 30-46 (Maze) bzw. 4-12 (Random), im letzten Drittel 58-134 beim Maze-Bot (Menschen/Orks am hoechsten, weil der Bot auf die teure Stufe-3-Verbesserung spart); das ist weniger als ein halbes Wellen-Einkommen und bleibt nicht dauerhaft hoch. Der Zufalls-Bot gibt fast alles aus.
- Orks sind solo am schwaechsten (Zufalls-Bot 0 Siege), Elfen/Untote am stabilsten; Menschen und Orks sparen im Endspiel am meisten Gold.

## Grenzen / offen (vorher)
- Der Bot nutzt Fraktionsspezialitaeten nicht gezielt (kein Kopfgeld-Plan, keine gezielte Hinrichtung) und spielt in Koop-Laeufen alle Slots gleich; gemischte Fraktionen sind nicht gemessen.
- Naechste Schritte mit dem PO: Orks-Flugabwehr, Gegnerstaerke je Spielerzahl, Preise/Faktoren bestaetigen.
