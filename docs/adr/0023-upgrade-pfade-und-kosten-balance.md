# ADR-0023: Upgrade-Pfade (Stufe 1-5, Spezialisierung ab Stufe 3) und Kosten-Balance

- **Status:** Accepted (alle Zahlenwerte sind Platzhalter, Balancing offen)
- **Datum:** 2026-12-01
- **Entscheider:** PO-Feedback nach Playtest, umgesetzt vom Gameplay-Engineering (Issues #74-#76); erweitert ADR-0022

## Kontext
PO-Feedback: (a) zu wenige Upgrades, (b) die vorhandenen waren fuer ihr Gold zu stark (Stufe 3 = doppelte Feuerrate plus Effekte fuer ca. das 8-fache des Kaufpreises, etwa 13x Wirkung fuer 11x Gold), (c) es war nicht erkennbar, ob ein Turm/Upgrade Flieger angreifen kann.

## Entscheidung
- **Stufen und Pfade.** Jeder Fraktionsturm hat 5 Stufen: Stufe 1 kaufen, Stufe 2 lineares Upgrade, ab Stufe 3 **Pfad A oder B** (dauerhafte Wahl bei Stufe 2 -> 3), Stufen 3-5 je Pfad. Jede Stufe ist eine eigene Shop-Definition (`<typ>`, `<typ>_2`, `<typ>_3a|3b`, `_4a|4b`, `_5a|5b`) mit `type`, `tier` (max. `SimWorld.MAX_TIER` = 5) und `path` ("a"|"b", nur ab `SimWorld.PATH_TIER` = 3). Neutrale Test-Tuerme (single/area/slow/poison) bleiben linear mit 3 Stufen.
- **Command.** `UpgradeCommand(cell, path)`, Wire-Schluessel `pa` ("" | "a" | "b", sonst abgelehnt). Stufe 2 -> 3 verlangt den Pfad, auf einem Pfad ist nur der eigene Pfad (oder "") erlaubt, linear nur "". Ablehnungsgruende: `invalid|phase|area|max|path|gold` (neu `path`: Pfad fehlt/falsch). Preis = `cost` der Zielstufe; `paid` = Summe der Kette (Snapshot prueft die Kette des Pfads). API: `next_tier_id(id, path)`, `upgrade_paths(id)` (`[""]` linear, `["a","b"]` Verzweigung, `[]` Maximum), `upgrade_cost(cell, path)`, `try_upgrade/preview_upgrade(player, cell, path)`.
- **Zielart als Upgrade-Effekt.** `targets` steht je Definition; Pfade koennen es erweitern (ground -> both). Datenregel (`data_error`): ein Upgrade darf `both` nie wieder auf `ground` verengen; jede Fraktion behaelt >= 2 Luftziel-Typen verschiedener Kategorien (Stufe 1, ADR-0022). Hash: Definitions-id (enthaelt Pfad) ist Teil der Identitaet, Content-Hash deckt alle Definitionen ab.
- **Validierung.** Pfad-Werte, "a" braucht "b" derselben Stufe, Vorstufe auf dem eigenen Pfad (Stufe 3: Stufe 2), Stufe nicht gleichzeitig linear und verzweigt, Stufen <= 5.
- **Teil-Upgrades verworfen.** Einzeln kaufbare Reichweite/Schaden/Feuerrate-Upgrades (Mehrfachzustand je Turm, kombinatorischer Hash/Snapshot, UI mit vielen Knoepfen) wurden nicht umgesetzt: Pfadstufen decken die Varianz ab (Feuerrate vs. Reichweite/Flaeche, Luft-Ausbau, Slow vs. Gift) mit einer einzigen Zustandsgroesse (`def_id`).
- **Kennzahl.** `TowerValue.effect_value` (`game/tools/tower_value.gd`, Spiegel im Generator): Effektwert (EW) ~ effektiver Schaden/s inkl. Streuung/Kette, Gift, Durchschlag, Luftfaehigkeit/-bonus, Hinrichtung, Kopfgeld, Reichweite, Slow als Unterstuetzung. Regeln (Test `test_upgrade_balance`): EW-Gewinn je Gold eines Upgrades <= EW je Gold eines neuen Stufe-1-Turms desselben Typs (Neukauf-Referenz); gleiches fuer den Gesamtwert; Untergrenze 15 % (keine Fallen); Cooldown nie unter 50 % von Stufe 1.
- **Kosten.** Faktoren in Daten/Generator (`COST_FACTORS_PM` = 1,0 / 1,1 / 1,5 / 2,2 / 3,3 x Kaufpreis fuer Stufe 1-5, Pfad B 1,1x, `RISE_MIN_PM` = jede Pfadstufe mindestens 120 % der vorigen); der Generator hebt Preise bis zur EW-Grenze (`MARGINAL_LIMIT_PM` 0,90 / 0,85 / 0,80 / 0,75) an. Tabelle: `game/tools/upgrade_report.gd`.
- **Gegnerstaerke je Spielerzahl (optional, Daten).** `rules.wave.hp_per_player_permille` (Standard 0 = aus, Bereich 0-5000): jede Welle bekommt je zusaetzlichem Roster-Spieler diesen Zuschlag auf die Gegner-HP (`WaveDirector._start_wave`; das Roster steht vor Tick 0 fest und ist im Snapshot, gespeichert wird nur das Ergebnis je Gegner, kein neuer Zustand). Spielwert: siehe `docs/design/BALANCE_FRAKTIONEN.md`.
- **Anzeige.** Siehe PR G2 (Zielart-Symbol, Pfadknoepfe, Tooltips).

## Folgen
- Content-Hash und Command-Payload aendern sich; alte Builds scheitern am Handshake. Bis Stufe 5 schwaecher pro Gold als zuvor: Gegnerstaerke/Wirtschaft in G3 nachziehen (`docs/design/BALANCE_FRAKTIONEN.md`).
- Neue Fraktionstuerme: nur ueber `tools/data/gen_faction_towers.py` (Daten, Namen de/en inkl. `translations.csv`).

## Verworfene Alternativen
- Einzelne Teil-Upgrades: siehe oben.
- Pfadwahl erst ab Stufe 4: weniger Unterschied zwischen Tuermen im Mittelspiel.
