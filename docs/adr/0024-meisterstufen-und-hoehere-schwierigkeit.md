# ADR-0024: Meisterstufen 6-8 (Endgame-Upgrades) und hoehere Schwierigkeit

- **Status:** Accepted (alle Zahlenwerte sind Platzhalter, Balancing offen)
- **Datum:** 2026-12-01
- **Entscheider:** PO-Feedback nach Playtest, umgesetzt vom Gameplay-Engineering (Issues #87-#89); erweitert ADR-0023

## Kontext
PO-Feedback: (1) mehr Upgrades fuer die Tuerme, die schwieriger zu erreichen sind (Endgame), (2) die Schwierigkeit allgemein soll steigen (der Maze-Bot gewann solo praktisch immer, Welle 50 = Sieg).

## Entscheidung
- **Stufen 6-8 ("Meisterstufen").** Jeder Fraktionsturm hat pro Pfad drei weitere Stufen (`SimWorld.MAX_TIER` = 8, `MASTER_TIER` = 6): Ids `<typ>_6a|6b` .. `_8a|8b`, Fortsetzung des gewaehlten Pfads (keine neue Pfadwahl). Stufe 8 traegt einen eigenen Namen je Pfad (z. B. Adlerauge, Gevatter Tod, Weltendonner). Kosten = Faktoren 4,0 / 5,8 / 8,5 x Kaufpreis (Stufe 6-8, `COST_FACTORS_PM`), dazu die EW-Untergrenze (Meisterstufen duerfen pro Gold schlechter sein; Grenze 0,95 / 0,90 / 0,85 des Neukaufs, Generator kalibriert den Schaden auf ca. 0,55 / 0,50 / 0,45). Gesamtpreis eines Turms bis Stufe 8: ca. 480-2300 Gold.
- **Freischaltbedingungen als Daten** (nur ab Stufe 6, sonst `data_error`): `unlock_wave` (Mindestzahl gestarteter Wellen, `SimWorld.wave_number()`; in der Bauphase = geschaffte Wellen) und `unlock_kills` (Kills dieses Turms). Standardwerte Stufe 6/7/8: Welle 18/26/34, Kills 12/30/60, Kills skaliert je Kategorie (Einzel x1,0, Flaeche x1,6, Slow x0,4, Spezial x0,8). Bedingungen sind je Stufe monoton steigend. Gold-Investition als Bedingung entfaellt: die Kette der Stufenpreise erzwingt sie bereits.
- **Kill-Zaehler.** `Tower.kills` (nur Treffer-Kills dieses Turms, auch Kette/Mehrfachschuss/Flaeche; Gift-Kills zaehlen nicht, sie gehen an den Besitzer). Bleibt beim Upgrade erhalten, ist im State-Hash, in `to_dict`/`load_dict` und im Snapshot (`kills` Pflicht, 0..2^40). `snapshot_error` lehnt Tuerme ab, deren `kills` unter `unlock_kills` ihrer Stufe liegt oder deren Stufe `unlock_wave` die aktuelle Welle des Directors uebersteigt (Exploit-Schutz bei Resync).
- **Ablehnungsgrund `locked`.** `UpgradeCommand` aendert sich nicht (Wire-Payload unveraendert); `try_upgrade/_upgrade_check` liefern `locked`, wenn Bedingungen offen sind (Reihenfolge: invalid, phase, area, max/path, locked, gold). API: `unlock_requirements(def_id)`, `unlock_unmet(building, target_id)`, `upgrade_unmet(cell, path)` (je `[{kind: wave|kills, need, have}]`). `MaulMode.rejection_of` meldet `locked` an die UI.
- **Neue Turmeffekte (Daten, alle optional):** `multi` (Mehrfachschuss: so viele weitere Ziele in Reichweite bekommen den vollen Treffer samt Effekten), `aura_slow_permille` (alle Gegner in Reichweite werden alle 10 Ticks um diese Promille verlangsamt, auch ohne Schuss, Flaechen-Slow-Aura), `kill_bonus_permille` (Seelen-Ernte: zusaetzliches Gold in Promille des Kill-Golds). Dazu die vorhandenen Effekte (Kette, Hinrichtung, Luftbonus, Gift, Rüstungsdurchschlag) in groesseren Werten je Pfad. Bereiche in `_SHOP_OPT_INTS`.
- **Kennzahl.** `TowerValue.effect_value` (und Generator-Spiegel) kennt `multi`, `aura_slow_permille`, `kill_bonus_permille`; `test_upgrade_balance` gilt unveraendert fuer alle 8 Stufen.
- **Bot.** Der Bot ueberspringt gesperrte Meisterstufen.

## Schwierigkeit (Issue #89)
Reine Datenaenderung in `rules.json` (keine neue Sim-Mechanik): `wave.hp_growth_permille` 1140 -> 1170, `wave.hp_per_player_permille` 300 -> 400, Gegnergeschwindigkeit +20 %, Ruestung armored 400 -> 600 und heavy 100 -> 300, Boss-HP 15000 -> 24000 Promille, Flieger-HP 500 -> 1000 Promille. Wirtschaft (Start-Gold, Kill-Gold, Rundenbonus) bleibt, damit Meisterstufen als Gold-Senke erreichbar sind. Messung Maze-Bot solo: Welle 38-45 (Mittel 41,8, keine Siege); Zufalls-Bot solo Median 25; Koop pro Kopf aehnlich. Vorher/nachher-Tabellen und Grenzen (Zufalls-Bot im Koop, Luftwellen im Koop): `docs/design/BALANCE_FRAKTIONEN.md`. Alle Werte Platzhalter.

## Folgen
- Content-Hash und Snapshot aendern sich (Tower `kills`); alte Builds scheitern am Handshake.
- Neue Turmdefinitionen weiterhin nur ueber `tools/data/gen_faction_towers.py` (Tabelle `MASTER`).

## Verworfene Alternativen
- Bedingung "Gesamtinvestition in den Turm": durch die Kostenkette redundant.
- Neue Pfadwahl bei Stufe 5 -> 6: waere ein dritter Zweig je Turm (UI/Daten x2), Meisterstufen setzen den Pfad fort.
