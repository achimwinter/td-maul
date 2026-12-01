#!/usr/bin/env python3
"""Erzeugt die Fraktions-Turmdaten game/data/maul/shop/<fraktion>_<typ>[_2|_3].json (Paket E, Issue #36).

Die erzeugten JSON-Dateien sind die Quelle der Wahrheit fuer das Spiel; dieses Skript ist nur Schreibhilfe:
Werte hier aendern, Skript starten (`python3 tools/data/gen_faction_towers.py`), Ergebnis committen.
Alle Zahlen sind ganzzahlig (Sim: nur Integer). Je Wert drei Eintraege = Stufe 1..3.
Zeilen- und Reihenfolge sind stabil (Hash/Content-Hash des Spiels haengt an den JSON-Inhalten).
"""
import json
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "game", "data", "maul", "shop")
ROMAN = ["", " II", " III"]

# Je Fraktion: Reihenfolge-Basis, Turmtypen. Pro Typ: Basisfelder + Listen je Stufe.
FACTIONS = {
    "elves": {"order": 100, "towers": [
        {"key": "ranger", "name": "Elfenwaldläufer", "en": "Elven ranger", "mode": "single", "category": "single",
         "targets": "both", "damage_type": "physical", "sprite": "single", "head": "single", "tint": "#8fe08f",
         "cost": [20, 50, 120], "damage": [4, 11, 32], "range": [4500] * 3, "radius": [0] * 3, "cooldown": [9, 8, 7],
         "extra": {"air_bonus_permille": [300, 400, 500], "armor_pierce_permille": [0, 100, 200]}},
        {"key": "starfall", "name": "Sternenregen", "en": "Starfall", "mode": "area", "category": "splash",
         "targets": "ground", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#b9e8ff",
         "cost": [40, 100, 240], "damage": [4, 10, 28], "range": [3800] * 3, "radius": [1800, 2000, 2300], "cooldown": [22, 20, 18],
         "extra": {}},
        {"key": "vine", "name": "Wurzelfessel", "en": "Entangling roots", "mode": "slow", "category": "slow",
         "targets": "both", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#6fd08f",
         "cost": [30, 75, 180], "damage": [2, 5, 11], "range": [3500] * 3, "radius": [0] * 3, "cooldown": [15, 14, 12],
         "extra": {"slow_permille": [350, 500, 650], "slow_ticks": [40, 50, 60]}},
        {"key": "prism", "name": "Mondlichtprisma", "en": "Moonlight prism", "mode": "single", "category": "special",
         "targets": "ground", "damage_type": "magic", "sprite": "single", "head": "area", "tint": "#d9c8ff",
         "cost": [45, 115, 270], "damage": [6, 16, 44], "range": [4000] * 3, "radius": [0] * 3, "cooldown": [14, 13, 12],
         "extra": {"chain": [2, 3, 4], "chain_range": [2200] * 3, "chain_permille": [700, 750, 800]}},
    ]},
    "humans": {"order": 200, "towers": [
        {"key": "crossbow", "name": "Armbrustschütze", "en": "Crossbowman", "mode": "single", "category": "single",
         "targets": "both", "damage_type": "physical", "sprite": "single", "head": "single", "tint": "#e8d9a8",
         "cost": [20, 50, 120], "damage": [5, 14, 40], "range": [4000] * 3, "radius": [0] * 3, "cooldown": [10, 9, 8],
         "extra": {"armor_pierce_permille": [0, 150, 300]}},
        {"key": "cannon", "name": "Kanone", "en": "Cannon", "mode": "area", "category": "splash",
         "targets": "ground", "damage_type": "physical", "sprite": "area", "head": "area", "tint": "#c9c9d6",
         "cost": [45, 110, 260], "damage": [7, 18, 48], "range": [4200] * 3, "radius": [2000, 2200, 2500], "cooldown": [26, 24, 22],
         "extra": {}},
        {"key": "net", "name": "Netzwerfer", "en": "Net thrower", "mode": "slow", "category": "slow",
         "targets": "ground", "damage_type": "physical", "sprite": "area", "head": "area", "tint": "#9fc0ff",
         "cost": [30, 75, 180], "damage": [2, 5, 12], "range": [3500] * 3, "radius": [0] * 3, "cooldown": [16, 15, 13],
         "extra": {"slow_permille": [300, 450, 600], "slow_ticks": [45, 55, 65]}},
        {"key": "mercenary", "name": "Söldnerlager", "en": "Mercenary camp", "mode": "single", "category": "special",
         "targets": "ground", "damage_type": "physical", "sprite": "gold_gen", "head": "single", "tint": "#ffe27a",
         "cost": [35, 90, 210], "damage": [4, 11, 30], "range": [3800] * 3, "radius": [0] * 3, "cooldown": [12, 11, 10],
         "extra": {"kill_bonus": [2, 4, 8]}},
    ]},
    "orcs": {"order": 300, "towers": [
        {"key": "axe", "name": "Axtschleuderer", "en": "Axe thrower", "mode": "single", "category": "single",
         "targets": "ground", "damage_type": "physical", "sprite": "single", "head": "single", "tint": "#e8815a",
         "cost": [20, 50, 120], "damage": [7, 19, 54], "range": [3500] * 3, "radius": [0] * 3, "cooldown": [12, 11, 10],
         "extra": {"armor_pierce_permille": [200, 300, 400]}},
        {"key": "catapult", "name": "Katapult", "en": "Catapult", "mode": "area", "category": "splash",
         "targets": "ground", "damage_type": "physical", "sprite": "area", "head": "area", "tint": "#d08a4a",
         "cost": [45, 110, 260], "damage": [8, 21, 56], "range": [4500] * 3, "radius": [2200, 2400, 2700], "cooldown": [30, 28, 26],
         "extra": {}},
        {"key": "drum", "name": "Kriegstrommel", "en": "War drum", "mode": "slow", "category": "slow",
         "targets": "both", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#e0a35a",
         "cost": [30, 75, 180], "damage": [4, 11, 28], "range": [3500] * 3, "radius": [0] * 3, "cooldown": [15, 14, 12],
         "extra": {"slow_permille": [250, 400, 550], "slow_ticks": [50, 60, 70]}},
        {"key": "totem", "name": "Berserkertotem", "en": "Berserker totem", "mode": "single", "category": "special",
         "targets": "ground", "damage_type": "physical", "sprite": "single", "head": "single", "tint": "#ff6a5a",
         "cost": [35, 90, 210], "damage": [5, 14, 40], "range": [3500] * 3, "radius": [0] * 3, "cooldown": [11, 10, 9],
         "extra": {"execute_below_permille": [400, 450, 500], "execute_bonus_permille": [1000, 1200, 1500]}},
    ]},
    "undead": {"order": 400, "towers": [
        {"key": "ghost", "name": "Klagender Geist", "en": "Wailing ghost", "mode": "single", "category": "single",
         "targets": "both", "damage_type": "magic", "sprite": "single", "head": "single", "tint": "#b9a8e8",
         "cost": [20, 50, 120], "damage": [4, 11, 32], "range": [4000] * 3, "radius": [0] * 3, "cooldown": [10, 9, 8],
         "extra": {}},
        {"key": "cauldron", "name": "Seuchenkessel", "en": "Plague cauldron", "mode": "area", "category": "splash",
         "targets": "ground", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#9be05a",
         "cost": [45, 110, 260], "damage": [3, 8, 22], "range": [3800] * 3, "radius": [1800, 2000, 2300], "cooldown": [24, 22, 20],
         "extra": {"poison_dmg": [2, 5, 11], "poison_ticks": [60, 70, 80]}},
        {"key": "frost", "name": "Totenfrost", "en": "Deathfrost", "mode": "slow", "category": "slow",
         "targets": "ground", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#7ad0e8",
         "cost": [30, 75, 180], "damage": [2, 5, 12], "range": [3500] * 3, "radius": [0] * 3, "cooldown": [15, 14, 12],
         "extra": {"slow_permille": [300, 450, 600], "slow_ticks": [40, 50, 60]}},
        {"key": "reaper", "name": "Seelenernter", "en": "Soul reaper", "mode": "poison", "category": "special",
         "targets": "ground", "damage_type": "magic", "sprite": "single", "head": "single", "tint": "#8a6ad0",
         "cost": [40, 100, 240], "damage": [2, 5, 12], "range": [3800] * 3, "radius": [0] * 3, "cooldown": [16, 15, 14],
         "extra": {"poison_dmg": [3, 7, 16], "poison_ticks": [70, 80, 90],
                   "execute_below_permille": [300, 350, 400], "execute_bonus_permille": [1500, 2000, 2500]}},
    ]},
}


def main() -> None:
    names_en = {}
    for fid, fdef in FACTIONS.items():
        for ti, t in enumerate(fdef["towers"]):
            for tier in range(3):
                tid = "%s_%s" % (fid, t["key"]) + ("" if tier == 0 else "_%d" % (tier + 1))
                d = {
                    "id": tid, "name": t["name"] + ROMAN[tier], "order": fdef["order"] + ti * 10 + tier,
                    "kind": "tower", "mode": t["mode"], "type": "%s_%s" % (fid, t["key"]), "tier": tier + 1,
                    "buyable": False, "cost": t["cost"][tier], "damage": t["damage"][tier], "range": t["range"][tier],
                    "radius": t["radius"][tier], "cooldown": t["cooldown"][tier], "targets": t["targets"],
                    "damage_type": t["damage_type"], "category": t["category"], "faction": fid,
                }
                for k, v in t["extra"].items():
                    d[k] = v[tier]
                d["look_sprite"] = t["sprite"]
                d["look_head"] = t["head"]
                d["look_tint"] = t["tint"]
                names_en[d["name"]] = t["en"] + ROMAN[tier]
                with open(os.path.join(OUT, tid + ".json"), "w", encoding="utf-8") as f:
                    json.dump(d, f, ensure_ascii=False)
                    f.write("\n")
    # Uebersetzungszeilen (de,en) fuer translations.csv: Schluessel = deutscher Name
    for de, en in names_en.items():
        print("%s,%s,%s" % (de, de, en))


if __name__ == "__main__":
    main()
