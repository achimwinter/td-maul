# Balancing-Kurzlauf je Fraktion (Paket E3, Issue #48)

Stand: 2026-12-01, Werte sind Annahmen (A) und Platzhalter. Messung mit dem Bot (`game/tools/bot_runner.gd`, nur Commands), auf der Spielkarte (26x26, Felsen), alle vier Slots spielen dieselbe Fraktion, 4 Seeds (1000-1003) je Strategie, Limit 30 Min Sim-Zeit.

Aufruf: `cd game && ~/tools/godot/godot --headless --path . -s tools/bot_runner.gd -- --seeds=4 --strategy=maze,random --faction=all --max-minutes=30 --md=/tmp/bal.md`
(`--faction=a,b|all`, Standard: neutraler Pool; Laufzeit 22 Min fuer alle 32 Spiele.)

## Lauf 1 (Ausgangswerte)
| Fraktion | Strategie | Welle med (min-max) | Kills med | Leben med | Erste Leaks |
|---|---|---|---|---|---|
| Elfen | maze | 34 (33-34) | 357 | 30 | keine |
| Elfen | random | 35 (31-39) | 379 | 30 | keine |
| Menschen | maze | 31 (30-37) | 317 | 30 | keine |
| Menschen | random | 33 (31-34) | 357 | 30 | keine |
| Orks | maze | 37 (30-38) | 395 | 30 | 2 von 4 Seeds (Wellen 25 und 35, Leben 26-27) |
| Orks | random | 32 (25-38) | 322 | 28 | 3 von 4 Seeds (Wellen 1, 15, 35; Leben 26-28) |
| Untote | maze | 33 (32-36) | 344 | 30 | keine |
| Untote | random | 35 (31-38) | 368 | 30 | keine |

Lesart: Kein Spiel wurde verloren oder gewonnen (30 Min Sim-Zeit reichen nicht fuer Welle 50). "Welle" ist hier vor allem ein Mass fuer die Raeumgeschwindigkeit (die naechste Welle startet nach Raeumung plus Bauphase). Alle Fraktionen liegen im selben Band (Welle 31-37 im Median). Auffaellig: Orks verlieren als einzige Leben, in den Flieger-Wellen (jede 5.). Ihr einziger Turm mit Luftziel ist die Kriegstrommel (Verlangsamung, geringer Schaden); der Bot behaelt sie wegen der Luft-Heuristik, sie war aber zu schwach.

## Anpassung
`orcs_drum` Schaden 3/8/20 -> 4/11/28 (Stufen 1-3). Sonst keine Aenderung (kein Fraktionswert wurde ueberschaetzt, die Faktoren Kill-Gold/Rundenbonus wirken im Bot kaum, weil er Gold nur fuer Steine nutzt).

## Lauf 2 (Orks nach Anpassung)
| Fraktion | Strategie | Welle med (min-max) | Kills med | Leben med |
|---|---|---|---|---|
| Orks | maze | 37 (31-38) | 399 | 30 |
| Orks | random | 32 (30-39) | 320 | 30 |

Keine Leaks mehr; Welle/Kills unveraendert im Band der anderen Fraktionen.

## Grenzen / offen
- Der Bot nutzt keine Fraktionsspezialitaeten gezielt (kein Kopfgeld-Gold-Plan, kein Fokus auf Hinrichtung, keine Mischung aus Luft-/Bodentuermen ausser der Luft-Heuristik) und spielt alle Slots mit derselben Fraktion. Das Wirtschafts-Gewicht der Menschen (115 % Kill-Gold, 110 % Rundengold) und der Untoten (125 % Rundengold) ist damit nicht gemessen.
- Gemischte Fraktionen im Koop (jeder Slot eine andere) sind nicht gebalanced; Test `test_faction_balance` sichert nur Mindestwerte (keine Fraktion verliert, Kills innerhalb Faktor 1,5).
- Naechste Schritte: Bot-Strategie "Wirtschaft" (Gold in Steine/Maze), Lauf bis Welle 50 (60-75 Min Sim-Zeit), Feintuning mit dem PO.
