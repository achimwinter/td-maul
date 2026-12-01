# Balancing-Kurzlauf je Fraktion (Kaufmodell, ADR-0022; Issue #66)

Stand: 2026-12-01. **Alle Werte sind Annahmen (A) und Platzhalter**, zu bestaetigen mit dem PO. Der frueher hier stehende Bericht (Zug-Mechanik, ADR-0018, Paket E3) ist mit dem Kaufmodell hinfaellig und ersetzt.

## Messung
Bot (`game/tools/bot.gd`, nur Commands: kaufen, platzieren, verbessern, verkaufen), alle Slots spielen dieselbe Fraktion, Spielkarte 26x26 mit Felsen, 3 Seeds (1000-1002) je Strategie, Limit 90 Min Sim-Zeit (Welle 50 = Sieg). Spalten "Gold vor Welle" = mittlerer Gold-Bestand der Slots beim Start jeder Welle (ungenutztes Gold; Median ueber alle Wellen bzw. das letzte Drittel), "Verlust in Flieger-Wellen" = Summe der in Flieger-Wellen verlorenen Leben.

Aufruf: `cd game && ~/tools/godot/godot --headless --path . -s tools/bot_runner.gd -- --seeds=3 --strategy=maze,random --faction=all --max-minutes=90 --set=players=1 --md=/tmp/bal.md` (`--set=players=N` waehlt die Spielerzahl, Laufzeit je Block ca. 5 Min).

Bot-Strategien: **maze** kauft zuerst 3 Tuerme, danach teilen sich Steine (Serpentinen-Waende, bis ca. 40 % der Turmausgaben) und Tuerme das Gold, kauft vor der ersten Flieger-Welle einen Luftziel-Turm und verbessert die niedrigste Stufe zuerst; **random** kauft/verbessert/verkauft zufaellig auf zufaelligen Kacheln.

## Wirtschaft (neu justiert)
| Wert | alt | neu | Begruendung |
|---|---|---|---|
| `start_gold` | 100 | 120 (Orks +30) | 6 Tuerme zu 20 Gold bzw. 3-4 gemischte; Bot besteht die ersten Wellen mit 3 gekauften Tuermen (Test mit 60 Gold: kein Leak in Welle 1-12), 4-8 Tuerme sind komfortabel |
| `wave.hp_growth_permille` | 1120 | 1140 | mit 1120 gewann selbst der Zufalls-Bot jedes Spiel; mit 1140 gewinnt der Maze-Bot knapp, der Zufalls-Bot verliert teils (1160: Maze-Bot am Limit, Zufalls-Bot verliert immer) |
| Kill-Gold, Rundenbonus, Fraktionsfaktoren | unveraendert | unveraendert | Bot-Gold-Bestand vor der Welle bleibt klein (siehe Tabelle) |
| Upgrade-Preise | (Kombinieren) | Stufe 2 ca. 2,5x, Stufe 3 ca. 8x Kaufpreis | Gold hat bis Welle 50 Verwendung: Stufe 3 aller Tuerme kostet mehrere tausend Gold, dazu weitere Tuerme/Steine |

## Ergebnis Solo (1 Spieler)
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

## Ergebnis Koop (4 Spieler, gleiche Fraktion, gemeinsames Maze)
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

## Lesart
- Der Maze-Bot gewinnt in allen Fraktionen (Humans eine Seed am 90-Min-Limit), der Zufalls-Bot verliert teils (Orks 0 Siege solo): das Band ist sinnvoll, der Sieg ist nicht geschenkt. 4 Spieler haben vier Mal so viel Gold bei gleichen Gegnern und gewinnen fast immer (Gegnerstaerke skaliert nicht mit der Spielerzahl, offene Frage an den PO).
- **Flieger:** Jede Fraktion hat jetzt zwei Luftziel-Typen. Solo verliert der Maze-Bot bei Elfen/Menschen 0-3 Leben in Flieger-Wellen, bei Untoten 8, bei **Orks 30** (Kriegstrommel + Totem sind als Flugabwehr die schwaechsten): offener Feinschliff (Orks-Luftbonus erhoehen oder Totem-Schaden), kein Fraktionswert wurde in diesem Lauf angepasst. Test `test_every_faction_handles_air_waves_and_spends_gold` sichert nur Mindestwerte (Flieger-Welle erreicht, <= 3 Leben verloren, Gold-Bestand < 400).
- **Ungenutztes Gold:** Median vor dem Wellenstart 30-46 (Maze) bzw. 4-12 (Random), im letzten Drittel 58-134 beim Maze-Bot (Menschen/Orks am hoechsten, weil der Bot auf die teure Stufe-3-Verbesserung spart); das ist weniger als ein halbes Wellen-Einkommen und bleibt nicht dauerhaft hoch. Der Zufalls-Bot gibt fast alles aus.
- Orks sind solo am schwaechsten (Zufalls-Bot 0 Siege), Elfen/Untote am stabilsten; Menschen und Orks sparen im Endspiel am meisten Gold.

## Grenzen / offen
- Der Bot nutzt Fraktionsspezialitaeten nicht gezielt (kein Kopfgeld-Plan, keine gezielte Hinrichtung) und spielt in Koop-Laeufen alle Slots gleich; gemischte Fraktionen sind nicht gemessen.
- Naechste Schritte mit dem PO: Orks-Flugabwehr, Gegnerstaerke je Spielerzahl, Preise/Faktoren bestaetigen.
