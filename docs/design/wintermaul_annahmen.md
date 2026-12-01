# Wintermaul-TD: Abgleich und Annahmen (Paket D)

Stand: PO-Zusammenfassung "Wintermaul TD" (Holz/Lumber ausdruecklich weggelassen). Wir erfinden keine Originalwerte: alles Folgende sind **Annahmen (A)**, konfigurierbar in `game/data/maul/`.

## Uebernommen
- Gegnertypen normal, fast, heavy (viele HP), armored (Ruestung), flying (`air`), boss; je Typ HP (`hp_permille` der Wellen-HP), Geschwindigkeit, Ruestung (`armor_permille`), Kill-Gold, Anzahl, Boden/Luft (`flying`). Wellenreihenfolge: `rules.wave.cycle` reihum, jede 5. Welle Luft (`air_every`), jede 10. Boss (hat Vorrang).
- Ruestung ist eine **ganzzahlige** Schadensreduktion in Promille (`damage * (1000 - armor) / 1000`, mindestens 1), deterministisch.
- Schadensart (A): `physical` (Ruestung wirkt) oder `magic` (ignoriert Ruestung). Gift ist immer magisch.
- Turmdaten: Name, `faction` (Feld vorhanden, Werte `""`, `elves`, `humans`, `orcs`, `undead`; Fraktionen: Paket E, ADR-0020), Preis (`cost`), Schaden, Angriffsgeschwindigkeit (`cooldown` in Ticks), Reichweite, `damage_type`, Zielart `targets` (`ground` | `both`), Angriffstyp (`mode`/`radius`: single/area), Spezialfaehigkeit (`slow_*`, `poison_*`), Stufe (`tier`), `category` (single, splash, slow, special).
- Kein Turm bekaempft alles effizient (A): Flaechenturm trifft nur Boden, Gift nur Boden und ist langsam, Einzelziel trifft Luft, ist aber gegen Ruestung schwach (physisch), Frost macht wenig Schaden.
- Wirtschaft: Kill-Gold (steigt mit der Welle) plus Rundengold; **kein Holz**. Invarianten (getestet): Gold nie negativ, Belohnung nie doppelt, ein Gegner stirbt/erreicht das Ziel nur einmal, nichts haengt fest, Tuerme feuern nur in Reichweite und auf erlaubte Zielart, Wellen in Datenreihenfolge.
- Sieg bei Welle 50 (PO-Entscheid, nicht 30), `rules.wave.win_wave`.

## Bewusste Abweichungen (A)
- **Mehrspieler:** Wintermaul hat je Spieler ein eigenes Feld und eigene Leben (bis 9). Hier: **ein gemeinsames Maze** mit Bauzonen je Spieler und gemeinsamen Leben (CORE_IDEA). Eigene Felder/Leben als spaeterer Modus moeglich; Spieler-Eliminierung gibt es nicht.
- Karte 26x26 mit Felsen statt der Originalfelder.

## Offene Originaldaten (nicht erfunden)
Spielversion, Turmlisten und -kosten, Schadenswerte, Wellenzusammensetzung, Start-Leben/-Gold des Originals sind unbekannt; unsere Zahlen sind Platzhalter aus Bot-Laeufen (`tools/bot_runner.gd`, siehe `UEBERGABE.md`).

## Balancing-Lauf (Bot, Stand D5)
`bot_runner --seeds=4 --strategy=maze,random --max-minutes=60` auf der Spielkarte (26x26, Felsen, Solo): Maze-Bot Welle 32-46 (Leben 15-30), Random-Bot Welle 45-50 (Leben 15-23); kein Lauf verloren, keiner siegreich innerhalb von 60 Min Sim-Zeit (ein Spiel bis Welle 50 dauert ca. 60-75 Min). Der Random-Bot ist stark, weil er viele Tuerme verteilt (kurzer Weg, viel Feuerkraft); der Serpentinen-Bot ist durch die Felsen gebremst. Werte (HP-Wachstum 1,12, Kill-Gold +6 % je Welle, Rundenbonus 10 + 2/Welle, Gegnertypen) bleiben Platzhalter und werden mit dem PO und den Fraktionen (Paket E) nachgezogen.

## Kaufmodell (ADR-0022, Annahmen A)
Wintermaul-Modell statt der frueheren Zug-Mechanik: Tuerme der gewaehlten Fraktion werden mit Gold gekauft und frei platziert; jeder Turm hat bis zu 3 Stufen (Upgrade in place gegen Gold, Preise in `cost` der Stufen-Datei: Stufe 1 Kaufpreis, Stufe 2/3 Upgrade-Preis), Verkauf erstattet 50 % des insgesamt investierten Golds, Steine kosten 10 Gold. Stufen bringen neue/staerkere Effekte und schnelleren Schuss. Alle Preise, Werte und die Wirtschaft (Startgold, Kill-Gold, Rundenbonus) sind **Platzhalter** und per Bot-Kurzlauf justiert (`BALANCE_FRAKTIONEN.md`).

## Fraktionen (Paket E, ADR-0020, Annahmen A)
Elfen, Menschen, Orks, Untote (PO-Vorgabe). Jede Fraktion hat vier Turmarten (single, splash, slow, special; je 3 Stufen), **mindestens zwei mit Zielart `both` in verschiedenen Kategorien** (Datenvalidierung), eigene Spezialeffekte und Gold-Faktoren (`rules.factions`). Die Werte sind Platzhalter.

| Fraktion | single | splash | slow | special | Gold |
|---|---|---|---|---|---|
| Elfen | Waldlaeufer (both, Luftbonus, Durchschlag, Kette) | Sternenregen (magisch) | Wurzelfessel (both) | Mondlichtprisma (Kettenschaden) | Standard |
| Menschen | Armbrustschuetze (both, Durchschlag) | Kanone | Netzwerfer (both, Kette) | Soeldnerlager (Kopfgeld) | Kill-Gold 115 %, Rundengold 110 % |
| Orks | Axtschleuderer (Durchschlag, Spaltschlag) | Katapult | Kriegstrommel (both) | Berserkertotem (both, Hinrichtung) | Rundengold 90 %, Startgold +30 |
| Untote | Klagender Geist (both, magisch, Kette) | Seuchenkessel (Gift-Flaeche) | Totenfrost (both, Gift) | Seelenernter (Gift + Hinrichtung) | Kill-Gold 90 %, Rundengold 125 % |

Balancing-Kurzlauf je Fraktion (Bot, 32 Spiele): `docs/design/BALANCE_FRAKTIONEN.md`. Alle Fraktionen im selben Band (Welle 31-37 in 30 Min); Orks bekamen eine staerkere Kriegstrommel (Luftabwehr).
