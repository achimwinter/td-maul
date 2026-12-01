# Spieldesign (abgeleitet aus CORE_IDEA.md)

**`CORE_IDEA.md` ist verbindlich.** Dieses Dokument legt nur dort Werte/Annahmen fest, wo die Kernidee offen lässt. Änderungen an der Kernidee macht der PO; Annahmen unten sind **änderbar**, aber nur per PR mit Hinweis an den PO.

## Umsetzung der Kernidee
| Kernidee | Umsetzung |
|---|---|
| Gebiet 100x100 Kacheln | `MapGen` erzeugt seedbasiert ein 100x100-Raster |
| Basis zufällig platziert | Zufallsposition mit Randabstand (>= 12 Kacheln zum Rand) |
| Straßen von Rand zur Basis, zufällig, nie seitlich benachbart | Mehrere Straßen (Standard 4), jede endet an einer anderen der 4 Seiten-Nachbarkacheln der Basis; zufällige Wege (gewichtetes A* mit Zufallskosten, ADR-0015); Zellen anderer Straßen und deren Seitennachbarn sind gesperrt |
| Gegner: 1 Straßenkachel/s | exakt 1 Kachel pro Sekunde (Sim läuft mit 20 Ticks/s, 50/1000 Kachel pro Tick) |
| Jede Welle spawnt vom Rand | Spawn am Straßenanfang am Spielfeldrand |
| Konstante EXP/Gold beim Tod | Werte in `data/rules.json` |
| Nur HP steigt exponentiell je Welle | `hp(n) = hp0 * growth^n` (ganzzahlig, Promille) |
| 1 Schaden an der Basis pro Gegner | fest |
| Shop: Türme und Hilfsgebäude gegen Gold | `BuyCommand`; Preis steigt je Kauf exponentiell (pro Gegenstandstyp) |
| Türme: nächster Gegner (einzeln), Fläche um nächsten Gegner | `single`, `area` |
| Hilfsgebäude: eigene Cooldowns, erzeugen Gold bzw. EXP | `gold_gen`, `exp_gen` |
| Upgrades: 1 Turm/Hilfsgebäude verbessern, Gold | `UpgradeCommand`: Wert, Cooldown senken, Reichweite (je nach Typ); Preis steigt je Stufe exponentiell |
| Level-up: 1 aus 3 Optionen | Pool: +EXP/s, +Gold/s, +Schaden für einen Turmtyp; 3 zufällige verschiedene (Stream `levelup`) |

## Annahmen (nicht in der Kernidee festgelegt)
1. **Endlos-Survival:** Kein Gewinnen; Spiel endet bei Basis-HP 0. Ergebnis = erreichte Welle.
2. **Basis-HP: 50** (Balancing v1, vorher 25). Anzahl Straßen: 4 (Maximum durch die Regel "nicht seitlich benachbart" an der Basis).
3. **Wellen:** alle 30 s eine neue Welle; je Straße **konstant 5 Gegner** (Kernidee: "for now only HP increases"), 1 s Abstand, erste Welle nach 20 s. Start-HP 10, Wachstum +14 % je Welle (siehe `docs/design/BALANCE_V1.md`).
4. **Gegner-Belohnung:** 2 Gold, 1 EXP je Gegner (konstant).
5. **Bauen:** auf beliebigen freien Kacheln außer Straße und Basis; je Kachel ein Gebäude.
6. **Start:** 70 Gold (genau 3 Einzeltürme).
7. **Treffer sofort (Hitscan)**, keine Projektile. Darstellung zeigt nur Effekte.
8. **Level-up pausiert nicht** die Sim (Lockstep-freundlich); offene Auswahlen sammeln sich in einer Warteschlange.
9. **Koop:** gemeinsame Basis, gemeinsames Gold/EXP/Level; jeder Spieler darf kaufen/upgraden/wählen (Commands tragen `player_id`).
10. Alle Spielzahlen stehen in `game/data/` (siehe `rules.json`), nicht im Code.

## Offene Designfragen an den PO
- Soll die Anzahl Straßen / Schwierigkeit pro Run variieren (später Roguelike-Meta)?
- Sollen Gegnertypen (schnell/stark) später dazukommen? Aktuell nur "mob" (Kernidee: "for now only HP increases").
