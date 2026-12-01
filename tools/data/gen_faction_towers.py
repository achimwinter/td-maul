#!/usr/bin/env python3
"""Erzeugt die Fraktions-Turmdaten game/data/maul/shop/<fraktion>_<typ>[_2|_3].json (Paket E, Issue #36).

Die erzeugten JSON-Dateien sind die Quelle der Wahrheit fuer das Spiel; dieses Skript ist nur Schreibhilfe:
Werte hier aendern, Skript starten (`python3 tools/data/gen_faction_towers.py`), Ergebnis committen.
Alle Zahlen sind ganzzahlig (Sim: nur Integer). Je Wert drei Eintraege = Stufe 1..3.
Kosten: Stufe 1 = Kaufpreis, Stufe 2/3 = Upgrade-Preis auf diese Stufe (ADR-0022); nur Stufe 1 ist kaufbar.
Zeilen- und Reihenfolge sind stabil (Hash/Content-Hash des Spiels haengt an den JSON-Inhalten).
"""
import json
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "game", "data", "maul", "shop")

# Je Fraktion: Reihenfolge-Basis, Turmtypen. Pro Typ: Basisfelder + Listen je Stufe.
# "names"/"en": Stufennamen de/en (Stufe 1..3). Preise: Stufe 1 Kaufpreis, Stufe 2/3 Upgrade-Preis (ADR-0022).
# Upgrades sind spuerbar: je Stufe neue/staerkere Effekte und schnellerer Schuss (Cooldown, Stufe 3 etwa doppelt so schnell).
FACTIONS = {
    "elves": {"order": 100, "towers": [
        {"key": "ranger", "names": ["Elfenwaldläufer", "Elfenjäger", "Elfenscharfschütze"], "en": ["Elven ranger", "Elven hunter", "Elven sharpshooter"],
         "mode": "single", "category": "single", "targets": "both", "damage_type": "physical", "sprite": "single", "head": "single", "tint": "#8fe08f",
         "cost": [20, 50, 160], "damage": [4, 10, 24], "range": [4500, 4700, 5000], "radius": [0] * 3, "cooldown": [9, 7, 4],
         "extra": {"air_bonus_permille": [300, 500, 800], "armor_pierce_permille": [0, 100, 300],
                   "chain": [0, 1, 2], "chain_range": [2000] * 3, "chain_permille": [500, 500, 600]}},
        {"key": "starfall", "names": ["Sternenregen", "Sternenschauer", "Sternensturm"], "en": ["Starfall", "Star shower", "Star storm"],
         "mode": "area", "category": "splash", "targets": "ground", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#b9e8ff",
         "cost": [40, 100, 320], "damage": [4, 9, 20], "range": [3800, 4000, 4200], "radius": [1800, 2300, 3000], "cooldown": [22, 17, 10],
         "extra": {"slow_permille": [0, 200, 350], "slow_ticks": [0, 30, 40]}},
        {"key": "vine", "names": ["Wurzelfessel", "Dornenranke", "Würgeranke"], "en": ["Entangling roots", "Thorn vine", "Strangler vine"],
         "mode": "slow", "category": "slow", "targets": "both", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#6fd08f",
         "cost": [30, 75, 240], "damage": [2, 4, 9], "range": [3500, 3700, 4000], "radius": [0] * 3, "cooldown": [15, 12, 8],
         "extra": {"slow_permille": [350, 500, 700], "slow_ticks": [40, 55, 70],
                   "poison_dmg": [0, 0, 4], "poison_ticks": [0, 0, 60]}},
        {"key": "prism", "names": ["Mondlichtprisma", "Mondlichtkristall", "Mondlichtkathedrale"], "en": ["Moonlight prism", "Moonlight crystal", "Moonlight cathedral"],
         "mode": "single", "category": "special", "targets": "ground", "damage_type": "magic", "sprite": "single", "head": "area", "tint": "#d9c8ff",
         "cost": [45, 115, 360], "damage": [6, 14, 30], "range": [4000, 4200, 4500], "radius": [0] * 3, "cooldown": [14, 11, 7],
         "extra": {"chain": [2, 3, 5], "chain_range": [2200, 2400, 2800], "chain_permille": [700, 750, 800]}},
    ]},
    "humans": {"order": 200, "towers": [
        {"key": "crossbow", "names": ["Armbrustschütze", "Armbrustjäger", "Balistenschütze"], "en": ["Crossbowman", "Crossbow hunter", "Ballista gunner"],
         "mode": "single", "category": "single", "targets": "both", "damage_type": "physical", "sprite": "single", "head": "single", "tint": "#e8d9a8",
         "cost": [20, 50, 160], "damage": [5, 13, 32], "range": [4000, 4300, 4600], "radius": [0] * 3, "cooldown": [10, 8, 5],
         "extra": {"armor_pierce_permille": [0, 150, 400], "air_bonus_permille": [0, 300, 500]}},
        {"key": "cannon", "names": ["Kanone", "Feldkanone", "Belagerungskanone"], "en": ["Cannon", "Field cannon", "Siege cannon"],
         "mode": "area", "category": "splash", "targets": "ground", "damage_type": "physical", "sprite": "area", "head": "area", "tint": "#c9c9d6",
         "cost": [45, 110, 360], "damage": [7, 16, 40], "range": [4200, 4400, 4600], "radius": [2000, 2400, 2900], "cooldown": [26, 21, 14],
         "extra": {"slow_permille": [0, 150, 250], "slow_ticks": [0, 30, 40], "armor_pierce_permille": [0, 0, 300]}},
        {"key": "net", "names": ["Netzwerfer", "Fangnetzwerfer", "Kettennetzwerfer"], "en": ["Net thrower", "Snare thrower", "Chain-net thrower"],
         "mode": "slow", "category": "slow", "targets": "both", "damage_type": "physical", "sprite": "area", "head": "area", "tint": "#9fc0ff",
         "cost": [30, 75, 240], "damage": [2, 5, 11], "range": [3500, 3700, 4000], "radius": [0] * 3, "cooldown": [16, 13, 9],
         "extra": {"slow_permille": [300, 450, 650], "slow_ticks": [45, 60, 75],
                   "chain": [0, 1, 2], "chain_range": [2000] * 3, "chain_permille": [500, 500, 600]}},
        {"key": "mercenary", "names": ["Söldnerlager", "Söldnerfestung", "Söldnerkommando"], "en": ["Mercenary camp", "Mercenary fortress", "Mercenary command"],
         "mode": "single", "category": "special", "targets": "ground", "damage_type": "physical", "sprite": "gold_gen", "head": "single", "tint": "#ffe27a",
         "cost": [35, 90, 280], "damage": [4, 10, 24], "range": [3800, 4000, 4200], "radius": [0] * 3, "cooldown": [12, 9, 6],
         "extra": {"kill_bonus": [2, 5, 10], "execute_below_permille": [0, 0, 300], "execute_bonus_permille": [0, 0, 1000]}},
    ]},
    "orcs": {"order": 300, "towers": [
        {"key": "axe", "names": ["Axtschleuderer", "Beilwerfer", "Schlächter"], "en": ["Axe thrower", "Cleaver thrower", "Slayer"],
         "mode": "single", "category": "single", "targets": "ground", "damage_type": "physical", "sprite": "single", "head": "single", "tint": "#e8815a",
         "cost": [20, 50, 160], "damage": [7, 17, 44], "range": [3500, 3700, 4000], "radius": [0] * 3, "cooldown": [12, 9, 6],
         "extra": {"armor_pierce_permille": [200, 350, 600], "chain": [0, 1, 2], "chain_range": [1800] * 3, "chain_permille": [600, 600, 700]}},
        {"key": "catapult", "names": ["Katapult", "Felsenschleuder", "Belagerungsturm"], "en": ["Catapult", "Boulder slinger", "Siege tower"],
         "mode": "area", "category": "splash", "targets": "ground", "damage_type": "physical", "sprite": "area", "head": "area", "tint": "#d08a4a",
         "cost": [45, 110, 360], "damage": [8, 19, 46], "range": [4500, 4700, 5000], "radius": [2200, 2600, 3100], "cooldown": [30, 24, 16],
         "extra": {"slow_permille": [0, 200, 300], "slow_ticks": [0, 30, 40]}},
        {"key": "drum", "names": ["Kriegstrommel", "Donnertrommel", "Weltentrommel"], "en": ["War drum", "Thunder drum", "World drum"],
         "mode": "slow", "category": "slow", "targets": "both", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#e0a35a",
         "cost": [30, 75, 240], "damage": [4, 10, 22], "range": [3500, 3700, 4000], "radius": [0] * 3, "cooldown": [15, 12, 8],
         "extra": {"slow_permille": [250, 400, 600], "slow_ticks": [50, 65, 80], "air_bonus_permille": [0, 300, 600]}},
        {"key": "totem", "names": ["Berserkertotem", "Kriegstotem", "Blutrausch-Totem"], "en": ["Berserker totem", "War totem", "Bloodlust totem"],
         "mode": "single", "category": "special", "targets": "both", "damage_type": "physical", "sprite": "single", "head": "single", "tint": "#ff6a5a",
         "cost": [35, 90, 280], "damage": [5, 12, 30], "range": [3500, 3700, 4000], "radius": [0] * 3, "cooldown": [11, 9, 5],
         "extra": {"execute_below_permille": [400, 450, 500], "execute_bonus_permille": [1000, 1200, 1500],
                   "air_bonus_permille": [0, 200, 400], "armor_pierce_permille": [0, 200, 400]}},
    ]},
    "undead": {"order": 400, "towers": [
        {"key": "ghost", "names": ["Klagender Geist", "Heulender Geist", "Banshee"], "en": ["Wailing ghost", "Howling ghost", "Banshee"],
         "mode": "single", "category": "single", "targets": "both", "damage_type": "magic", "sprite": "single", "head": "single", "tint": "#b9a8e8",
         "cost": [20, 50, 160], "damage": [4, 10, 24], "range": [4000, 4300, 4600], "radius": [0] * 3, "cooldown": [10, 8, 5],
         "extra": {"air_bonus_permille": [0, 300, 600], "chain": [0, 1, 3], "chain_range": [2000] * 3, "chain_permille": [500, 500, 600]}},
        {"key": "cauldron", "names": ["Seuchenkessel", "Pestkessel", "Seuchenbrunnen"], "en": ["Plague cauldron", "Pestilence cauldron", "Plague well"],
         "mode": "area", "category": "splash", "targets": "ground", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#9be05a",
         "cost": [45, 110, 360], "damage": [3, 7, 16], "range": [3800, 4000, 4300], "radius": [1800, 2300, 2900], "cooldown": [24, 19, 13],
         "extra": {"poison_dmg": [2, 6, 14], "poison_ticks": [60, 75, 90], "slow_permille": [0, 0, 300], "slow_ticks": [0, 0, 40]}},
        {"key": "frost", "names": ["Totenfrost", "Leichenfrost", "Ewiger Frost"], "en": ["Deathfrost", "Corpse frost", "Eternal frost"],
         "mode": "slow", "category": "slow", "targets": "both", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#7ad0e8",
         "cost": [30, 75, 240], "damage": [2, 5, 11], "range": [3500, 3700, 4000], "radius": [0] * 3, "cooldown": [15, 12, 8],
         "extra": {"slow_permille": [300, 450, 650], "slow_ticks": [40, 55, 70], "poison_dmg": [0, 3, 7], "poison_ticks": [0, 50, 70]}},
        {"key": "reaper", "names": ["Seelenernter", "Seelenschnitter", "Seelenfürst"], "en": ["Soul reaper", "Soul harvester", "Soul lord"],
         "mode": "poison", "category": "special", "targets": "ground", "damage_type": "magic", "sprite": "single", "head": "single", "tint": "#8a6ad0",
         "cost": [40, 100, 320], "damage": [2, 5, 11], "range": [3800, 4000, 4300], "radius": [0] * 3, "cooldown": [16, 13, 9],
         "extra": {"poison_dmg": [3, 7, 16], "poison_ticks": [70, 80, 90],
                   "execute_below_permille": [300, 350, 400], "execute_bonus_permille": [1500, 2000, 2500],
                   "chain": [0, 0, 2], "chain_range": [2000] * 3, "chain_permille": [500, 500, 600]}},
    ]},
}

# Optik je Turm (Technical Art, Issue #73): eigene Sprites aus tools/art/gen_towers.py (Region building/<fraktion>_<typ>/<Stufe-1>,
# head/<...>). `look_sprite`/`look_head` bleiben gueltige Fallbacks (Sim prueft sie gegen die alten Sprites), `look_art`/`look_head_art`
# nennen die eigenen Sprites. head: "aim" = dreht zum Ziel, "orb" = schwebt/pulsiert, None = kein Kopf. dy = Kopf-Abstand
# zur Kachelmitte in Pixeln (negativ = hoeher; im JSON als `look_head_up`, positiv, die Sim erlaubt keine negativen Zahlen). proj = Projektilsprite (fx/proj/<stil>), hit = Partikelart beim Treffer.
LOOK = {
    "elves_ranger": ("aim", -19, "arrow"), "elves_starfall": ("orb", -20, "arrow"), "elves_vine": ("orb", -20, "arrow"),
    "elves_prism": ("orb", -16, "arrow"),
    "humans_crossbow": ("aim", -19, "bolt"), "humans_cannon": ("aim", -14, "stone"), "humans_net": ("aim", -23, "bolt"),
    "humans_mercenary": (None, 0, "bolt"),
    "orcs_axe": ("aim", -20, "axe"), "orcs_catapult": ("aim", -10, "stone"), "orcs_drum": ("orb", -14, "axe"),
    "orcs_totem": ("orb", -26, "axe"),
    "undead_ghost": ("orb", -24, "soul"), "undead_cauldron": ("orb", -20, "soul"), "undead_frost": ("orb", -12, "soul"),
    "undead_reaper": ("aim", -24, "soul"),
}
HIT = {"elves": "leaf", "humans": "spark", "orcs": "bone", "undead": "soul"}


def main() -> None:
    names_en = {}
    for fid, fdef in FACTIONS.items():
        for ti, t in enumerate(fdef["towers"]):
            for tier in range(3):
                tid = "%s_%s" % (fid, t["key"]) + ("" if tier == 0 else "_%d" % (tier + 1))
                d = {
                    "id": tid, "name": t["names"][tier], "order": fdef["order"] + ti * 10 + tier,
                    "kind": "tower", "mode": t["mode"], "type": "%s_%s" % (fid, t["key"]), "tier": tier + 1,
                    "buyable": tier == 0, "cost": t["cost"][tier], "damage": t["damage"][tier], "range": t["range"][tier],
                    "radius": t["radius"][tier], "cooldown": t["cooldown"][tier], "targets": t["targets"],
                    "damage_type": t["damage_type"], "category": t["category"], "faction": fid,
                }
                for k, v in t["extra"].items():
                    d[k] = v[tier]
                d["look_sprite"] = t["sprite"]
                d["look_head"] = t["head"]
                d["look_tint"] = t["tint"]
                art = "%s_%s" % (fid, t["key"])
                head, dy, proj = LOOK[art]
                d["look_art"] = art
                d["look_head_art"] = art if head else ""
                d["look_head_mode"] = head or "none"
                d["look_head_up"] = -dy
                d["look_mod"] = "#ffffff"
                d["look_proj"] = proj
                d["look_hit"] = HIT[fid]
                names_en[d["name"]] = t["en"][tier]
                with open(os.path.join(OUT, tid + ".json"), "w", encoding="utf-8") as f:
                    json.dump(d, f, ensure_ascii=False)
                    f.write("\n")
    # Uebersetzungszeilen (de,en) fuer translations.csv: Schluessel = deutscher Name
    for de, en in names_en.items():
        print("%s,%s,%s" % (de, de, en))


if __name__ == "__main__":
    main()
