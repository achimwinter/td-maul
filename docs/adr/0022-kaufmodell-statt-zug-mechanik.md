# ADR-0022: Kaufmodell statt Zug-Mechanik

- **Status:** Accepted (ersetzt ADR-0018; alle Zahlenwerte sind Platzhalter, Balancing offen). Nachtrag: Stufen jetzt bis 5 mit Pfaden, siehe ADR-0023
- **Datum:** 2026-12-01
- **Entscheider:** PO-Entscheidung, umgesetzt vom Gameplay-Engineering (Issues #64-#66)

## Kontext
Die Zug-Mechanik (ADR-0018: 5 zufaellige Tuerme ziehen, einen behalten, Rest wird zu Steinen, Hand-Tuerme gratis, Kombinieren) war eine Erfindung des Auftraggebers und ist nicht gewollt. Vorbild ist Wintermaul: Tuerme kaufen, frei platzieren, gegen Gold verbessern, verkaufen.

## Entscheidung
- **Kaufen.** Jeder Spieler kauft Tuerme seiner Fraktion (`rules.factions[].pool`, neutraler Pool `rules.shop.pool` fuer Slots ohne Fraktion) mit Gold und platziert sie frei in der Bauphase, so viele er sich leisten kann. `BuildCommand` prueft Kaufbarkeit (`buyable`, nur Stufe 1) und Zugehoerigkeit zum eigenen Pool (Grund `unavailable`). Gold je Spieler, nie negativ.
- **Upgrade in place.** Neuer `UpgradeCommand(cell)`: der eigene Turm bekommt die naechste Stufe (Daten `type`/`tier`, max. `SimWorld.MAX_TIER` = 3). Preis = `cost` der Zielstufe (bei Stufe 2/3 ist `cost` der Upgrade-Preis, Stufe 1 der Kaufpreis). Nur Bauphase und eigener Bereich (wie Bauen), Gruende `invalid|phase|area|max|gold`; Kachel bleibt Hindernis, Wege aendern sich nicht (kein Wegrechen-Budget).
- **Verkauf** erstattet `sell_permille` (50 %) des insgesamt investierten Golds (`paid` = Summe der Stufenpreise; der Snapshot erzwingt genau diesen Wert, sonst Ablehnung).
- **Steine** bleiben einfache Wegblocker (kaufbar, 10 Gold, Verkauf 50 %).
- **Entfernt:** Hand, `KeepCommand`, `CombineCommand`, `rules.draw`, RNG-Streams `draw_<id>`, `hands`/`drawn` in Hash/Snapshot, zugehoerige UI, Tutorial- und Hilfetexte.
- **Flugabwehr (PO).** Jede Fraktion hat mindestens zwei Turmtypen mit Luftziel (`targets=both`) in verschiedenen Kategorien; `SimWorld.data_error` lehnt Fraktionen mit weniger ab (Test `test_every_faction_has_two_anti_air_types`). Alle Tuerme sind jederzeit kaufbar, daher kann Luftabwehr nie "nicht gezogen" sein.
- **Spuerbare Upgrades (PO).** Jede Stufe bringt neue oder staerkere Effekte (Ketten-/Streuschaden, staerkere Verlangsamung, Gift, Luftbonus, Ruestungsdurchschlag, Hinrichtung, Kopfgeld) und einen deutlich kuerzeren Cooldown (Stufe 3 etwa doppelt so schnelle Schussfolge). Alles Daten (`tools/data/gen_faction_towers.py`), ganzzahlig. Die Darstellung zeigt die Stufe (Groesse, Tint/Glow, Sterne, Strahlen/Explosionen in Turmfarbe, Dauer passend zur Schussfolge).
- **Wirtschaft.** Startgold, Kill-Gold und Rundenbonus sind so justiert, dass die ersten Wellen mit etwa 4-8 gekauften Tuermen schaffbar sind; Upgrade-Preise skalieren mit der Stufe, damit Gold bis Welle 50 sinnvoll ausgegeben werden kann. Messwerte: `docs/design/BALANCE_FRAKTIONEN.md`.

## Folgen
- Content-Hash und Command-Katalog aendern sich (`build`, `sell`, `ready`, `upgrade`); Koop-Handshake erkennt alte Builds.
- Spieler koennen Wegsperren durch Steinkauf weiter exakt planen; Tests: `tests/maul/sim/test_purchase.gd`.

## Verworfene Alternativen
- Zug-Mechanik beibehalten und nur Kombinieren entfernen: haelt die ungewollte Zufallskomponente und macht Gold fast nutzlos.
- Upgrade als Neubau auf der Kachel (ohne eigenen Command): nicht atomar, Verkaufswert und Reihenfolge im Lockstep unklar.
