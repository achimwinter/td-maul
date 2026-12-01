# ADR-0020: Fraktionen (Elfen, Menschen, Orks, Untote)

- **Status:** Accepted (Zahlenwerte sind Platzhalter, Balancing in Issue #48)
- **Datum:** 2026-12-01
- **Entscheider:** Gameplay-Engineering (Fork TD Maul, Paket E, Issue #36, PO-Wunsch)

## Kontext
Jeder Spieler soll vor dem Start eine Fraktion waehlen; jede Fraktion hat eigene Turmarten (Namen, Werte, Spezialeffekte), eigene Gold-Faktoren und zieht in der Zug-Mechanik (ADR-0018) aus ihrem eigenen Pool. Alles datengetrieben, deterministisch, im Koop je Spieler.

## Entscheidung
**Daten.** `data/maul/rules.json` bekommt `factions` (optional, max. 8): `id` (`elves|humans|orcs|undead`), `name`/`text` (i18n-Schluessel), `pool` (Stufe-1-Tuerme der Fraktion, jeder mit `faction == id`), `kill_gold_permille`, `round_bonus_permille`, `start_gold_bonus`. Die Tuerme liegen wie alle anderen in `data/maul/shop/` (`<fraktion>_<typ>[_2|_3].json`, je Typ drei Stufen, eigener `type` je Fraktion, damit Kombinieren nie Fraktionen mischt). Je Fraktion mindestens die Kategorien single, splash, slow, special und mindestens ein Turm mit `targets = both`. `tools/data/gen_faction_towers.py` erzeugt die JSON-Dateien (Schreibhilfe, die Dateien sind Quelle der Wahrheit). `rules.draw.pool` bleibt der neutrale Pool (Slot ohne Fraktion, Tests/Bots).

**Spezialeffekte als Turmdaten (alle optional, ganzzahlig, ohne neuen Zustand).** `armor_pierce_permille` (ignorierter Ruestungsanteil), `air_bonus_permille` (Mehrschaden gegen Flieger), `execute_below_permille` + `execute_bonus_permille` (Mehrschaden gegen Gegner unter X % HP), `chain` + `chain_range` + `chain_permille` (Kettenschaden auf die naechsten weiteren Gegner, Reihenfolge Abstand dann id), `kill_bonus` (Gold je Kill an den Besitzer). Slow/Gift gelten fuer jeden Turm, der die Werte hat (auch Flaechenturm). Darstellung: `look_sprite`, `look_head`, `look_tint` (vorhandene Sprites plus Tint, keine neuen Assets).

**Sim.** `SimWorld.factions[slot]` (`""` = neutral), gesetzt per `set_factions(ids, facs)` nur vor dem ersten Tick, alles oder nichts (unbekannte Fraktion => `false`, nichts geaendert); danach werden die Haende aus dem Pool der Fraktion neu gezogen (RNG-Stream `draw_<slot>`), der Startgold-Bonus gutgeschrieben. `pool_of(slot)` steuert Ziehung (Start und jede Bauphase). Kill-Gold wird mit dem Faktor der Fraktion des Gold-Empfaengers skaliert, der Rundenbonus je Spieler mit seinem Faktor. `factions` liegt im State-Hash, im Snapshot (validiert: Laenge, bekannte Fraktion, Handkarten gehoeren zum Pool der Fraktion) und ueber `rules`/`shop` im Content-Hash.

**Wahl/Netz (Issue #47).** Die Fraktionswahl ist kein Command, sondern Teil des Start-Handshakes (`start.info.factions`, ausgerichtet an `players`), validiert im Client (`_valid_start`) und in `build_world`.

## Konsequenzen
- Neue Fraktion = neue Shop-Dateien plus ein Eintrag in `rules.factions`; neue Effekte brauchen Code in `Tower`.
- Pool-Aenderungen aendern den Content-Hash (Koop-Handshake erkennt Versionsunterschiede).

## Alternativen
- **Fraktion als Command im Spiel:** Wahl waere nach dem Start moeglich, Hand-/Gold-Neuberechnung mitten im Spiel unnoetig kompliziert.
- **Ein globaler Pool mit Fraktions-Filter:** Pool muesste zur Laufzeit gefiltert werden; explizite Pools sind einfacher zu pruefen und zu balancen.
