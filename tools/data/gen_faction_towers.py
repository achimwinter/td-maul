#!/usr/bin/env python3
"""Erzeugt die Fraktions-Turmdaten game/data/maul/shop/<fraktion>_<typ>[_2|_3a|_3b|_4a|...].json (ADR-0022, ADR-0023).

Die erzeugten JSON-Dateien sind die Quelle der Wahrheit fuer das Spiel; dieses Skript ist nur Schreibhilfe:
Werte hier aendern, Skript starten (`python3 tools/data/gen_faction_towers.py`), Ergebnis committen.
Alle Zahlen sind ganzzahlig (Sim: nur Integer). Alle Werte sind Platzhalter (Balancing: docs/design/BALANCE_FRAKTIONEN.md).

Stufen: 1 = Kaufpreis, 2 = lineares Upgrade, ab Stufe 3 Spezialisierungspfad "a" oder "b" (dauerhafte Wahl), Stufen 3-5 je Pfad,
Stufen 6-8 = Meisterstufen (ADR-0024, Endgame): sehr teuer (COST_FACTORS_PM) und mit Freischaltbedingungen als Daten (`unlock_wave` =
Mindestzahl gestarteter Wellen, `unlock_kills` = Kills dieses Turms, je Kategorie skaliert, UNLOCK/KILL_SCALE_PM), eigene Effekte je Pfad (MASTER).
Kosten: Preis der Zielstufe = Basispreis (Stufe 1) * COST_FACTORS_PM[stufe-1] / 1000 * Pfadfaktor (cost_pm) / 1000.
Die Faktoren steigen mit der Stufe (steile Kostenkurve); die Kennzahl "Effektwert je Gold" (game/tools/tower_value.gd,
Test test_upgrade_balance) verlangt, dass ein Upgrade pro Gold nie effizienter ist als ein neuer Stufe-1-Turm.
Spielwerte je Stufe stammen aus Multiplikatoren auf Stufe 1 (dmg/cd in Promille, rng/rad als Zuschlag) plus Effektlisten.
Reihenfolge und Dateien sind stabil (Hash/Content-Hash des Spiels haengt an den JSON-Inhalten).
"""
import csv
import glob
import json
import os
import sys

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
OUT = os.path.join(ROOT, "game", "data", "maul", "shop")
CSV = os.path.join(ROOT, "game", "locale", "translations.csv")

# Kennzahl "Effektwert" (EW), Spiegel von game/tools/tower_value.gd (dort massgeblich, Test test_upgrade_balance).
TPS = 20
# Obergrenze fuer den EW-Gewinn je Gold eines Upgrades relativ zum Neukauf eines Stufe-1-Turms (je Zielstufe 2..5, Promille).
# Liegt der Faktor-Preis darunter, hebt der Generator den Preis auf diese Untergrenze an (Upgrade nie effizienter als Neukauf).
MARGINAL_LIMIT_PM = {2: 900, 3: 850, 4: 800, 5: 750, 6: 950, 7: 900, 8: 850}
SLOW_SUPPORT = 40.0   # EW je 100 % Verlangsamung bei voller Abdeckung (Slow unterstuetzt alle Tuerme)


def effect_value(d: dict) -> float:
    cd = float(max(1, d["cooldown"]))
    dps = d["damage"] * TPS / cd
    targets = 1.0
    if d["mode"] == "area":
        targets += 0.9 * d["radius"] / 1000.0
    elif d.get("chain", 0) > 0:
        targets += 0.6 * d["chain"] * d.get("chain_permille", 0) / 1000.0
    dot = d.get("poison_dmg", 0) * (d.get("poison_ticks", 0) // 10) * TPS / cd * 0.5
    v = (dps + dot) * targets
    if d["damage_type"] == "physical":
        v *= 1.0 + 0.3 * d.get("armor_pierce_permille", 0) / 1000.0
    if d["targets"] == "both":
        v *= 1.2 * (1.0 + 0.2 * d.get("air_bonus_permille", 0) / 1000.0)
    if d.get("execute_below_permille", 0) > 0:
        v *= 1.0 + 0.2 * d["execute_below_permille"] / 1000.0 * d.get("execute_bonus_permille", 0) / 1000.0
    v *= 1.0 + 0.05 * d.get("kill_bonus", 0)
    v *= 1.0 + 0.5 * d.get("kill_bonus_permille", 0) / 1000.0
    v *= 1.0 + 0.6 * d.get("multi", 0)
    v += SLOW_SUPPORT * d.get("aura_slow_permille", 0) / 1000.0
    v += SLOW_SUPPORT * d.get("slow_permille", 0) / 1000.0 * min(1.0, d.get("slow_ticks", 0) / cd)
    v *= 1.0 + 0.15 * (d["range"] - 4000.0) / 1000.0
    return v


# Kostenfaktoren in Promille des Basispreises je Zielstufe 1..5 (Stufe 1 = Kaufpreis). Steigend = steile Kurve.
COST_FACTORS_PM = [1000, 1100, 1500, 2200, 3300, 4000, 5800, 8500]
RISE_MIN_PM = 1200   # jede Stufe kostet mindestens 120 % der vorigen Upgrade-Stufe (steile Kurve)
ROMAN = {3: "III", 4: "IV", 5: "V", 6: "VI", 7: "VII", 8: "VIII"}
# Meisterstufen 6-8: Freischaltung (Welle, Kills des Turms) und Skalierung der Kills je Kategorie (Promille), Standardwerte fuer Werte
# relativ zu Stufe 5 (Schaden, Feuerpause, Reichweite, Radius). Alle Werte Platzhalter (Balancing: docs/design/BALANCE_FRAKTIONEN.md).
UNLOCK = [(18, 12), (26, 30), (34, 60)]
KILL_SCALE_PM = {"single": 1000, "splash": 1600, "slow": 400, "special": 800}
M_EFF_PM = (550, 500, 450)    # Ziel: EW-Gewinn je Gold der Meisterstufe relativ zum Neukauf (Schaden wird danach kalibriert, s. u.)
M_DMG_CAP_PM = 4000           # Schaden-Obergrenze der Kalibrierung relativ zu Stufe 5 (Promille)
M_CD = (940, 880, 820)        # Feuerpause-Promille relativ zu Stufe 5 (Untergrenze 50 % von Stufe 1, Test)
M_RNG = (100, 200, 300)       # Reichweiten-Zuschlag auf Stufe 5
M_RAD = (200, 350, 500)       # Radius-Zuschlag auf Stufe 5 (nur Flaechenturm)
LIN = {"dmg": 1700, "cd": 880, "rng": 200}   # lineares Upgrade Stufe 2 (Standard), je Turm ueberschreibbar


def P(de, en, dmg, cd, rng=(0, 0, 0), rad=(0, 0, 0), air=0, x=None, cost=1000):
    """Pfaddefinition. dmg/cd: Promille der Stufe-1-Werte je Stufe 3..5; rng/rad: Zuschlag auf Stufe 1; air: erste Stufe mit Luftziel."""
    return {"de": de, "en": en, "dmg": list(dmg), "cd": list(cd), "rng": list(rng), "rad": list(rad), "air": air, "x": x or {}, "cost": cost}


# Je Fraktion: order-Basis, Turmtypen. Turm: Basisfelder, x1 = Effekte Stufe 1, x2 = Effekte Stufe 2 (sonst von Stufe 1 geerbt),
# t2 = Abweichungen vom linearen Upgrade, paths = {"a": P(...), "b": P(...)}.
FACTIONS = {
    "elves": {"order": 100, "towers": [
        {"key": "ranger", "names": ["Elfenwaldläufer", "Elfenjäger"], "en": ["Elven ranger", "Elven hunter"],
         "mode": "single", "category": "single", "targets": "both", "damage_type": "physical", "sprite": "single", "head": "single", "tint": "#8fe08f",
         "cost": 20, "damage": 4, "range": 4500, "radius": 0, "cooldown": 9,
         "x1": {"air_bonus_permille": 300, "armor_pierce_permille": 0, "chain": 0, "chain_range": 2000, "chain_permille": 500},
         "x2": {"air_bonus_permille": 400, "armor_pierce_permille": 100}, "t2": {},
         "paths": {
             "a": P("Windpfeil", "Windarrow", (2000, 2400, 2900), (720, 640, 580), (200, 300, 400),
                    x={"chain": [1, 1, 2], "chain_permille": [500, 550, 600], "armor_pierce_permille": [100, 150, 200], "air_bonus_permille": [400, 450, 500]}),
             "b": P("Falkenauge", "Hawkeye", (1900, 2300, 2800), (820, 780, 740), (500, 800, 1100),
                    x={"air_bonus_permille": [600, 800, 1000], "armor_pierce_permille": [150, 250, 350]}, cost=850)}},
        {"key": "starfall", "names": ["Sternenregen", "Sternenschauer"], "en": ["Starfall", "Star shower"],
         "mode": "area", "category": "splash", "targets": "ground", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#b9e8ff",
         "cost": 40, "damage": 4, "range": 3800, "radius": 1800, "cooldown": 22,
         "x1": {"slow_permille": 0, "slow_ticks": 0, "air_bonus_permille": 0},
         "x2": {"slow_permille": 150, "slow_ticks": 30}, "t2": {"rad": 300},
         "paths": {
             "a": P("Meteorschauer", "Meteor shower", (2200, 2800, 3500), (800, 740, 680), (200, 300, 400), (600, 900, 1200),
                    x={"slow_permille": [200, 200, 250], "slow_ticks": [30, 30, 35]}),
             "b": P("Himmelsregen", "Sky rain", (2000, 2200, 2500), (850, 800, 760), (300, 500, 700), (500, 700, 900), air=4,
                    x={"slow_permille": [250, 300, 350], "slow_ticks": [40, 45, 50], "air_bonus_permille": [0, 300, 500]}, cost=1100)}},
        {"key": "vine", "names": ["Wurzelfessel", "Dornenranke"], "en": ["Entangling roots", "Thorn vine"],
         "mode": "slow", "category": "slow", "targets": "both", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#6fd08f",
         "cost": 30, "damage": 2, "range": 3500, "radius": 0, "cooldown": 15,
         "x1": {"slow_permille": 350, "slow_ticks": 40, "poison_dmg": 0, "poison_ticks": 0},
         "x2": {"slow_permille": 450, "slow_ticks": 50}, "t2": {},
         "paths": {
             "a": P("Dornenwall", "Thorn wall", (1900, 2400, 3000), (800, 740, 700), (200, 300, 400),
                    x={"slow_permille": [550, 650, 750], "slow_ticks": [55, 65, 75]}, cost=600),
             "b": P("Giftranke", "Venom vine", (1800, 2200, 2800), (850, 800, 750), (200, 300, 400),
                    x={"slow_permille": [450, 450, 500], "slow_ticks": [50, 50, 55], "poison_dmg": [2, 4, 7], "poison_ticks": [50, 60, 70]}, cost=1100)}},
        {"key": "prism", "names": ["Mondlichtprisma", "Mondlichtkristall"], "en": ["Moonlight prism", "Moonlight crystal"],
         "mode": "single", "category": "special", "targets": "ground", "damage_type": "magic", "sprite": "single", "head": "area", "tint": "#d9c8ff",
         "cost": 45, "damage": 6, "range": 4000, "radius": 0, "cooldown": 14,
         "x1": {"chain": 2, "chain_range": 2200, "chain_permille": 700, "air_bonus_permille": 0},
         "x2": {"chain_range": 2400}, "t2": {},
         "paths": {
             "a": P("Lichtlanze", "Light lance", (2400, 3000, 3800), (800, 740, 680), (300, 500, 700),
                    x={"chain": [2, 2, 3], "chain_permille": [700, 750, 800]}),
             "b": P("Himmelsprisma", "Sky prism", (1800, 2100, 2500), (850, 800, 760), (300, 400, 500), air=3,
                    x={"chain": [3, 4, 5], "chain_permille": [700, 750, 800], "chain_range": [2600, 2900, 3200], "air_bonus_permille": [200, 300, 400]}, cost=1100)}},
    ]},
    "humans": {"order": 200, "towers": [
        {"key": "crossbow", "names": ["Armbrustschütze", "Armbrustjäger"], "en": ["Crossbowman", "Crossbow hunter"],
         "mode": "single", "category": "single", "targets": "both", "damage_type": "physical", "sprite": "single", "head": "single", "tint": "#e8d9a8",
         "cost": 20, "damage": 5, "range": 4000, "radius": 0, "cooldown": 10,
         "x1": {"armor_pierce_permille": 0, "air_bonus_permille": 0},
         "x2": {"armor_pierce_permille": 100, "air_bonus_permille": 150}, "t2": {},
         "paths": {
             "a": P("Repetierarmbrust", "Repeater crossbow", (1900, 2300, 2800), (700, 620, 560), (200, 300, 400),
                    x={"armor_pierce_permille": [150, 200, 250], "air_bonus_permille": [200, 250, 300]}, cost=800),
             "b": P("Balliste", "Ballista", (2400, 3100, 4000), (900, 860, 820), (400, 700, 1000),
                    x={"armor_pierce_permille": [250, 350, 450], "air_bonus_permille": [300, 450, 600]}, cost=1100)}},
        {"key": "cannon", "names": ["Kanone", "Feldkanone"], "en": ["Cannon", "Field cannon"],
         "mode": "area", "category": "splash", "targets": "ground", "damage_type": "physical", "sprite": "area", "head": "area", "tint": "#c9c9d6",
         "cost": 45, "damage": 7, "range": 4200, "radius": 2000, "cooldown": 26,
         "x1": {"slow_permille": 0, "slow_ticks": 0, "armor_pierce_permille": 0, "air_bonus_permille": 0},
         "x2": {"slow_permille": 100, "slow_ticks": 30}, "t2": {"rad": 200},
         "paths": {
             "a": P("Mörser", "Mortar", (2300, 2900, 3600), (850, 800, 760), (200, 300, 400), (500, 800, 1100),
                    x={"slow_permille": [100, 150, 200], "slow_ticks": [30, 35, 40], "armor_pierce_permille": [0, 100, 200]}),
             "b": P("Flakkanone", "Flak cannon", (1800, 2100, 2500), (780, 720, 660), (300, 500, 700), (300, 400, 500), air=4,
                    x={"armor_pierce_permille": [0, 100, 200], "air_bonus_permille": [0, 400, 600]}, cost=1100)}},
        {"key": "net", "names": ["Netzwerfer", "Fangnetzwerfer"], "en": ["Net thrower", "Snare thrower"],
         "mode": "slow", "category": "slow", "targets": "both", "damage_type": "physical", "sprite": "area", "head": "area", "tint": "#9fc0ff",
         "cost": 30, "damage": 2, "range": 3500, "radius": 0, "cooldown": 16,
         "x1": {"slow_permille": 300, "slow_ticks": 45, "chain": 0, "chain_range": 2000, "chain_permille": 500, "air_bonus_permille": 0},
         "x2": {"slow_permille": 400, "slow_ticks": 55}, "t2": {},
         "paths": {
             "a": P("Kettennetz", "Chain net", (1900, 2300, 2800), (800, 740, 700), (200, 300, 400),
                    x={"slow_permille": [450, 500, 550], "slow_ticks": [60, 65, 70], "chain": [1, 2, 3], "chain_permille": [500, 550, 600]}, cost=650),
             "b": P("Fangnetz", "Trap net", (1800, 2100, 2500), (850, 800, 760), (300, 500, 700),
                    x={"slow_permille": [550, 700, 800], "slow_ticks": [65, 75, 85], "chain": [0, 0, 1], "air_bonus_permille": [200, 350, 500]}, cost=650)}},
        {"key": "mercenary", "names": ["Söldnerlager", "Söldnerfestung"], "en": ["Mercenary camp", "Mercenary fortress"],
         "mode": "single", "category": "special", "targets": "ground", "damage_type": "physical", "sprite": "gold_gen", "head": "single", "tint": "#ffe27a",
         "cost": 35, "damage": 4, "range": 3800, "radius": 0, "cooldown": 12,
         "x1": {"kill_bonus": 2, "execute_below_permille": 0, "execute_bonus_permille": 0, "air_bonus_permille": 0},
         "x2": {"kill_bonus": 3}, "t2": {},
         "paths": {
             "a": P("Kopfgeldjäger", "Bounty hunter", (2000, 2400, 2900), (760, 700, 640), (200, 300, 400),
                    x={"kill_bonus": [4, 6, 8], "execute_below_permille": [200, 250, 300], "execute_bonus_permille": [800, 1000, 1200]}),
             "b": P("Bogensöldner", "Archer mercenaries", (1800, 2200, 2700), (800, 740, 700), (400, 600, 800), air=3,
                    x={"kill_bonus": [3, 4, 5], "air_bonus_permille": [200, 350, 500]}, cost=1100)}},
    ]},
    "orcs": {"order": 300, "towers": [
        {"key": "axe", "names": ["Axtschleuderer", "Beilwerfer"], "en": ["Axe thrower", "Cleaver thrower"],
         "mode": "single", "category": "single", "targets": "ground", "damage_type": "physical", "sprite": "single", "head": "single", "tint": "#e8815a",
         "cost": 20, "damage": 7, "range": 3500, "radius": 0, "cooldown": 12,
         "x1": {"armor_pierce_permille": 200, "chain": 0, "chain_range": 1800, "chain_permille": 600, "air_bonus_permille": 0},
         "x2": {"armor_pierce_permille": 300}, "t2": {},
         "paths": {
             "a": P("Schlächterbeil", "Butcher axe", (2200, 2800, 3500), (780, 700, 640), (200, 300, 400),
                    x={"armor_pierce_permille": [400, 500, 600], "chain": [1, 1, 2], "chain_permille": [600, 650, 700]}),
             "b": P("Wurfspeere", "Javelins", (1800, 2100, 2500), (820, 760, 700), (500, 800, 1100), air=3,
                    x={"armor_pierce_permille": [300, 350, 400], "air_bonus_permille": [300, 450, 600]}, cost=1100)}},
        {"key": "catapult", "names": ["Katapult", "Felsenschleuder"], "en": ["Catapult", "Boulder slinger"],
         "mode": "area", "category": "splash", "targets": "ground", "damage_type": "physical", "sprite": "area", "head": "area", "tint": "#d08a4a",
         "cost": 45, "damage": 8, "range": 4500, "radius": 2200, "cooldown": 30,
         "x1": {"slow_permille": 0, "slow_ticks": 0, "poison_dmg": 0, "poison_ticks": 0, "air_bonus_permille": 0},
         "x2": {"slow_permille": 100, "slow_ticks": 30}, "t2": {"rad": 200},
         "paths": {
             "a": P("Felsbrocken", "Boulders", (2300, 3000, 3800), (850, 800, 760), (200, 300, 400), (500, 800, 1100),
                    x={"slow_permille": [150, 200, 250], "slow_ticks": [30, 35, 40]}),
             "b": P("Flammenschleuder", "Flame slinger", (1800, 2100, 2500), (800, 740, 680), (300, 400, 500), (400, 600, 800), air=4,
                    x={"poison_dmg": [2, 4, 6], "poison_ticks": [50, 60, 70], "air_bonus_permille": [0, 300, 500]}, cost=1100)}},
        {"key": "drum", "names": ["Kriegstrommel", "Donnertrommel"], "en": ["War drum", "Thunder drum"],
         "mode": "slow", "category": "slow", "targets": "both", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#e0a35a",
         "cost": 30, "damage": 4, "range": 3800, "radius": 0, "cooldown": 15,
         "x1": {"slow_permille": 250, "slow_ticks": 50, "air_bonus_permille": 300},
         "x2": {"slow_permille": 350, "slow_ticks": 60, "air_bonus_permille": 450}, "t2": {},
         "paths": {
             "a": P("Donnerhall", "Thunder roar", (2000, 2500, 3200), (780, 700, 640), (200, 300, 400),
                    x={"slow_permille": [400, 450, 500], "air_bonus_permille": [650, 850, 1050]}, cost=650),
             "b": P("Kriegsgesang", "War chant", (1800, 2100, 2500), (820, 770, 720), (200, 300, 400),
                    x={"slow_permille": [500, 600, 700], "slow_ticks": [65, 75, 85], "air_bonus_permille": [500, 550, 600]}, cost=600)}},
        {"key": "totem", "names": ["Berserkertotem", "Kriegstotem"], "en": ["Berserker totem", "War totem"],
         "mode": "single", "category": "special", "targets": "both", "damage_type": "physical", "sprite": "single", "head": "single", "tint": "#ff6a5a",
         "cost": 35, "damage": 6, "range": 3800, "radius": 0, "cooldown": 11,
         "x1": {"execute_below_permille": 400, "execute_bonus_permille": 1000, "air_bonus_permille": 300, "armor_pierce_permille": 0},
         "x2": {"execute_bonus_permille": 1100, "air_bonus_permille": 450, "armor_pierce_permille": 100}, "t2": {},
         "paths": {
             "a": P("Blutrausch", "Bloodlust", (2000, 2500, 3100), (740, 660, 600), (200, 300, 400),
                    x={"execute_below_permille": [450, 500, 550], "execute_bonus_permille": [1300, 1500, 1800], "armor_pierce_permille": [200, 300, 400], "air_bonus_permille": [500, 550, 600]}),
             "b": P("Himmelsfluch", "Sky curse", (1900, 2300, 2800), (800, 740, 680), (500, 800, 1100),
                    x={"air_bonus_permille": [750, 1050, 1400], "execute_bonus_permille": [1100, 1200, 1300], "armor_pierce_permille": [100, 200, 300]}, cost=1100)}},
    ]},
    "undead": {"order": 400, "towers": [
        {"key": "ghost", "names": ["Klagender Geist", "Heulender Geist"], "en": ["Wailing ghost", "Howling ghost"],
         "mode": "single", "category": "single", "targets": "both", "damage_type": "magic", "sprite": "single", "head": "single", "tint": "#b9a8e8",
         "cost": 20, "damage": 5, "range": 4200, "radius": 0, "cooldown": 9,
         "x1": {"air_bonus_permille": 500, "chain": 0, "chain_range": 2000, "chain_permille": 500},
         "x2": {"air_bonus_permille": 650}, "t2": {},
         "paths": {
             "a": P("Banshee-Chor", "Banshee choir", (1900, 2300, 2800), (720, 640, 580), (200, 300, 400),
                    x={"chain": [1, 2, 3], "chain_permille": [500, 550, 600], "air_bonus_permille": [700, 750, 800]}),
             "b": P("Seelenfeuer", "Soulfire", (1900, 2300, 2800), (840, 800, 760), (500, 800, 1100),
                    x={"air_bonus_permille": [800, 1000, 1200], "chain": [0, 1, 1], "chain_permille": [500, 500, 550]}, cost=1100)}},
        {"key": "cauldron", "names": ["Seuchenkessel", "Pestkessel"], "en": ["Plague cauldron", "Pestilence cauldron"],
         "mode": "area", "category": "splash", "targets": "ground", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#9be05a",
         "cost": 45, "damage": 3, "range": 3800, "radius": 1800, "cooldown": 24,
         "x1": {"poison_dmg": 2, "poison_ticks": 60, "slow_permille": 0, "slow_ticks": 0, "air_bonus_permille": 0},
         "x2": {"poison_dmg": 3, "poison_ticks": 65}, "t2": {"rad": 200},
         "paths": {
             "a": P("Pestwolke", "Plague cloud", (2000, 2400, 2900), (850, 800, 760), (200, 300, 400), (500, 800, 1100),
                    x={"poison_dmg": [5, 7, 9], "poison_ticks": [70, 80, 90], "slow_permille": [0, 100, 150], "slow_ticks": [0, 30, 35]}),
             "b": P("Geisterdampf", "Ghost vapor", (1800, 2100, 2500), (820, 770, 720), (300, 500, 700), (300, 500, 700), air=4,
                    x={"poison_dmg": [4, 6, 8], "poison_ticks": [65, 75, 85], "slow_permille": [100, 150, 200], "slow_ticks": [30, 35, 40], "air_bonus_permille": [0, 300, 500]}, cost=1100)}},
        {"key": "frost", "names": ["Totenfrost", "Leichenfrost"], "en": ["Deathfrost", "Corpse frost"],
         "mode": "slow", "category": "slow", "targets": "both", "damage_type": "magic", "sprite": "area", "head": "area", "tint": "#7ad0e8",
         "cost": 30, "damage": 2, "range": 3500, "radius": 0, "cooldown": 15,
         "x1": {"slow_permille": 300, "slow_ticks": 40, "poison_dmg": 0, "poison_ticks": 0},
         "x2": {"slow_permille": 400, "slow_ticks": 50}, "t2": {},
         "paths": {
             "a": P("Ewiges Eis", "Eternal ice", (1800, 2400, 2900), (820, 760, 720), (200, 300, 400),
                    x={"slow_permille": [500, 600, 700], "slow_ticks": [55, 65, 75]}, cost=600),
             "b": P("Frostbrand", "Frostbrand", (2000, 2600, 3300), (800, 740, 680), (300, 500, 700),
                    x={"slow_permille": [400, 400, 450], "slow_ticks": [50, 50, 55], "poison_dmg": [3, 5, 8], "poison_ticks": [50, 60, 70]}, cost=1100)}},
        {"key": "reaper", "names": ["Seelenernter", "Seelenschnitter"], "en": ["Soul reaper", "Soul harvester"],
         "mode": "poison", "category": "special", "targets": "ground", "damage_type": "magic", "sprite": "single", "head": "single", "tint": "#8a6ad0",
         "cost": 40, "damage": 2, "range": 3800, "radius": 0, "cooldown": 16,
         "x1": {"poison_dmg": 3, "poison_ticks": 70, "execute_below_permille": 300, "execute_bonus_permille": 1500, "chain": 0, "chain_range": 2000,
                "chain_permille": 500, "air_bonus_permille": 0},
         "x2": {"poison_dmg": 5, "poison_ticks": 75, "execute_bonus_permille": 1700}, "t2": {},
         "paths": {
             "a": P("Sensenmann", "Grim reaper", (2000, 2500, 3100), (780, 720, 660), (200, 300, 400),
                    x={"poison_dmg": [7, 10, 14], "poison_ticks": [80, 90, 100], "execute_below_permille": [350, 400, 450], "execute_bonus_permille": [2000, 2400, 2800]}),
             "b": P("Seelenjäger", "Soul hunter", (1800, 2200, 2700), (800, 740, 700), (400, 600, 800), air=3,
                    x={"poison_dmg": [5, 6, 8], "poison_ticks": [70, 75, 80], "chain": [0, 1, 1], "chain_permille": [500, 550, 600], "air_bonus_permille": [300, 450, 600]}, cost=1100)}},
    ]},
}

# Meisterstufen 6-8 je Pfad: (Name Stufe 8 de, en, Effektlisten fuer Stufe 6/7/8). Nicht genannte Effekte bleiben auf dem Wert von Stufe 5.
# Neue Meister-Effekte: multi (Mehrfachschuss), aura_slow_permille (Verlangsamungs-Aura), kill_bonus_permille (Seelen-Ernte: Gold),
# dazu Kette/Hinrichtung/Luftbonus/Gift/Slow aus den Pfaden. `rad` = optionaler Radius-Zuschlag (Standard M_RAD).
MASTER = {
    "elves_ranger": {
        "a": ("Sturmschütze", "Storm shooter", {"chain": [2, 3, 3], "chain_permille": [650, 700, 750], "multi": [0, 0, 1], "armor_pierce_permille": [250, 300, 350]}),
        "b": ("Adlerauge", "Eagle eye", {"air_bonus_permille": [1300, 1600, 2000], "armor_pierce_permille": [450, 550, 650],
                                         "execute_below_permille": [0, 0, 200], "execute_bonus_permille": [0, 0, 4000]})},
    "elves_starfall": {
        "a": ("Weltenbrand", "World blaze", {"slow_permille": [250, 300, 350], "slow_ticks": [35, 40, 45], "aura_slow_permille": [0, 0, 300]}),
        "b": ("Sternensturz", "Star plunge", {"slow_permille": [400, 450, 500], "slow_ticks": [55, 60, 65], "air_bonus_permille": [700, 900, 1200],
                                              "aura_slow_permille": [0, 250, 350]})},
    "elves_vine": {
        "a": ("Urwald", "Primal forest", {"slow_permille": [800, 850, 880], "slow_ticks": [80, 85, 90], "aura_slow_permille": [400, 500, 600]}),
        "b": ("Pestranke", "Plague vine", {"poison_dmg": [8, 10, 13], "poison_ticks": [75, 80, 90], "multi": [0, 1, 2]})},
    "elves_prism": {
        "a": ("Sonnenlanze", "Sun lance", {"chain": [3, 4, 5], "chain_permille": [850, 900, 950], "chain_range": [2800, 3000, 3200]}),
        "b": ("Regenbogenprisma", "Rainbow prism", {"chain": [5, 5, 6], "chain_permille": [800, 850, 900], "air_bonus_permille": [500, 650, 800],
                                                   "multi": [0, 0, 1]})},
    "humans_crossbow": {
        "a": ("Schnellfeuer-Batterie", "Rapid-fire battery", {"multi": [0, 1, 2], "armor_pierce_permille": [300, 350, 400]}),
        "b": ("Belagerungsballiste", "Siege ballista", {"armor_pierce_permille": [550, 650, 800], "air_bonus_permille": [750, 900, 1100],
                                                        "execute_below_permille": [0, 150, 250], "execute_bonus_permille": [0, 3000, 5000]})},
    "humans_cannon": {
        "a": ("Belagerungsmörser", "Siege mortar", {"slow_permille": [250, 300, 350], "slow_ticks": [45, 50, 55], "armor_pierce_permille": [300, 400, 500]}),
        "b": ("Flakbatterie", "Flak battery", {"air_bonus_permille": [750, 950, 1200], "armor_pierce_permille": [300, 400, 500]})},
    "humans_net": {
        "a": ("Netzwerk", "Web of nets", {"chain": [4, 5, 6], "chain_permille": [650, 700, 750], "slow_permille": [600, 650, 700],
                                         "aura_slow_permille": [0, 0, 300]}),
        "b": ("Stahlfalle", "Steel trap", {"slow_permille": [850, 880, 900], "slow_ticks": [95, 105, 115], "air_bonus_permille": [650, 800, 1000],
                                           "multi": [0, 1, 2]})},
    "humans_mercenary": {
        "a": ("Kopfgeldkönig", "Bounty king", {"kill_bonus": [10, 13, 16], "kill_bonus_permille": [0, 500, 1000],
                                               "execute_below_permille": [350, 400, 450], "execute_bonus_permille": [1400, 1700, 2000]}),
        "b": ("Söldnerhauptmann", "Mercenary captain", {"kill_bonus": [5, 6, 8], "kill_bonus_permille": [200, 300, 500],
                                                        "air_bonus_permille": [650, 800, 1000], "multi": [0, 0, 1]})},
    "orcs_axe": {
        "a": ("Schädelspalter", "Skull splitter", {"armor_pierce_permille": [700, 800, 900], "chain": [2, 3, 3], "chain_permille": [750, 800, 850],
                                                   "execute_below_permille": [0, 0, 250], "execute_bonus_permille": [0, 0, 2500]}),
        "b": ("Speerhagel", "Spear hail", {"air_bonus_permille": [750, 900, 1100], "multi": [0, 1, 2], "armor_pierce_permille": [450, 500, 550]})},
    "orcs_catapult": {
        "a": ("Bergsturz", "Rockslide", {"slow_permille": [300, 350, 400], "slow_ticks": [45, 50, 55], "armor_pierce_permille": [100, 200, 300],
                                         "aura_slow_permille": [0, 0, 300]}),
        "b": ("Feuersturm", "Firestorm", {"poison_dmg": [8, 9, 11], "poison_ticks": [75, 80, 90], "air_bonus_permille": [700, 850, 1000]})},
    "orcs_drum": {
        "a": ("Weltendonner", "World thunder", {"slow_permille": [550, 600, 650], "aura_slow_permille": [350, 450, 550],
                                                "air_bonus_permille": [1250, 1500, 1800]}),
        "b": ("Schlachtlied", "Battle hymn", {"slow_permille": [750, 800, 850], "slow_ticks": [95, 105, 115], "aura_slow_permille": [0, 350, 450],
                                              "air_bonus_permille": [650, 700, 800], "multi": [0, 1, 2]})},
    "orcs_totem": {
        "a": ("Blutgott", "Blood god", {"execute_below_permille": [600, 650, 700], "execute_bonus_permille": [2200, 2800, 3500],
                                        "armor_pierce_permille": [500, 600, 700], "kill_bonus_permille": [0, 300, 500]}),
        "b": ("Himmelsbrecher", "Skybreaker", {"air_bonus_permille": [1700, 2000, 2400], "execute_bonus_permille": [1400, 1500, 1600],
                                               "armor_pierce_permille": [400, 500, 600], "multi": [0, 1, 2]})},
    "undead_ghost": {
        "a": ("Todesschrei", "Death wail", {"chain": [3, 3, 4], "chain_permille": [650, 700, 750], "air_bonus_permille": [850, 900, 1000],
                                            "multi": [0, 0, 1]}),
        "b": ("Seelenbrand", "Soul pyre", {"air_bonus_permille": [1400, 1700, 2100], "chain": [1, 2, 3], "chain_permille": [600, 650, 700],
                                           "kill_bonus_permille": [300, 500, 700]})},
    "undead_cauldron": {
        "a": ("Seuchenfürst", "Plague lord", {"poison_dmg": [10, 12, 15], "poison_ticks": [85, 90, 100], "slow_permille": [200, 250, 300],
                                              "slow_ticks": [40, 45, 50], "aura_slow_permille": [0, 0, 300]}),
        "b": ("Geisternebel", "Ghost fog", {"poison_dmg": [9, 11, 13], "poison_ticks": [85, 90, 100], "air_bonus_permille": [700, 900, 1100],
                                            "slow_permille": [250, 300, 350], "aura_slow_permille": [0, 250, 350]})},
    "undead_frost": {
        "a": ("Ewiger Winter", "Eternal winter", {"slow_permille": [800, 850, 880], "slow_ticks": [85, 95, 105], "aura_slow_permille": [400, 500, 600]}),
        "b": ("Frostfeuer", "Frostfire", {"poison_dmg": [9, 10, 12], "poison_ticks": [75, 80, 90], "slow_permille": [500, 550, 600], "multi": [0, 1, 2]})},
    "undead_reaper": {
        "a": ("Gevatter Tod", "Lord of death", {"execute_below_permille": [500, 550, 600], "execute_bonus_permille": [3000, 3300, 3700],
                                                "poison_dmg": [16, 18, 21], "poison_ticks": [85, 90, 100], "kill_bonus_permille": [300, 600, 1000]}),
        "b": ("Seelensammler", "Soul collector", {"chain": [1, 2, 2], "chain_permille": [650, 700, 750], "air_bonus_permille": [750, 900, 1100],
                                                  "kill_bonus_permille": [400, 600, 900], "multi": [0, 0, 1]})},
}

# Optik je Turm (Technical Art, Issue #73): eigene Sprites aus tools/art/gen_towers.py (Region building/<fraktion>_<typ>/<Stufe-1>,
# head/<...>). `look_sprite`/`look_head` bleiben gueltige Fallbacks (Sim prueft sie gegen die alten Sprites), `look_art`/`look_head_art`
# nennen die eigenen Sprites. head: "aim" = dreht zum Ziel, "orb" = schwebt/pulsiert, None = kein Kopf. dy = Kopf-Abstand
# zur Kachelmitte in Pixeln (negativ = hoeher; im JSON als `look_head_up`, positiv, die Sim erlaubt keine negativen Zahlen). proj = Projektilsprite (fx/proj/<stil>), hit = Partikelart beim Treffer.
# Stufen 4/5 und Pfade nutzen die Stufe-3-Optik (Look-Index wird in der Darstellung begrenzt).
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


def scaled(base: int, pm: int) -> int:
    return max(1, (base * pm + 500) // 1000)


def tower_defs(fid: str, fdef: dict, ti: int, t: dict):
    """Liefert [(id, dict, de_name, en_name)] in fester Reihenfolge: Stufe 1, 2, dann 3a, 3b, 4a, 4b, 5a, 5b."""
    keys = []
    ctype0 = "%s_%s" % (fid, t["key"])
    master = MASTER[ctype0]
    for src in [t["x1"], t["x2"]] + [p["x"] for p in t["paths"].values()] + [m[2] for m in master.values()]:
        for k in src:
            if k not in keys:
                keys.append(k)
    x1 = {k: t["x1"].get(k, 0) for k in keys}
    if "chain" in x1:
        x1.setdefault("chain_range", 2000)
    out = []
    base_order = fdef["order"] + ti * 20
    ctype = "%s_%s" % (fid, t["key"])

    prev_ev = {}   # Pfad -> EW der Vorstufe (Pfad "" = Stufe 1/2 gemeinsam; Stufe-2-EW gilt fuer beide Pfade)
    prev_cost = {}  # Pfad -> Upgrade-Preis der Vorstufe
    prev_dmg = {}  # Pfad -> Schaden der Vorstufe (Meisterstufen)
    ref = [0.0]    # EW je Gold des Neukaufs (Stufe 1)

    def make(tier: int, path: str, name: str, en: str, stats: dict, x: dict, targets: str, slot: int) -> None:
        pf = 1000
        if path:
            pf = t["paths"][path]["cost"]
        cost = max(1, (t["cost"] * COST_FACTORS_PM[tier - 1] * pf + 500_000) // 1_000_000) if tier > 1 else t["cost"]
        tid = ctype + ("" if tier == 1 else "_%d%s" % (tier, path) if path else "_%d" % tier)
        d = {"id": tid, "name": name, "order": base_order + slot, "kind": "tower", "mode": t["mode"], "type": ctype, "tier": tier}
        if path:
            d["path"] = path
        d.update({"buyable": tier == 1, "cost": cost, "damage": stats["damage"], "range": stats["range"], "radius": stats["radius"],
                  "cooldown": stats["cooldown"], "targets": targets, "damage_type": t["damage_type"], "category": t["category"], "faction": fid})
        for k in keys:
            d[k] = x[k]
        if tier >= 6:
            uw, uk = UNLOCK[tier - 6]
            d["unlock_wave"] = uw
            d["unlock_kills"] = max(1, uk * KILL_SCALE_PM[t["category"]] // 1000)
        d["look_sprite"] = t["sprite"]
        d["look_head"] = t["head"]
        d["look_tint"] = t["tint"]
        art = ctype
        head, dy, proj = LOOK[art]
        d["look_art"] = art
        d["look_head_art"] = art if head else ""
        d["look_head_mode"] = head or "none"
        d["look_head_up"] = -dy
        d["look_mod"] = "#ffffff"
        d["look_proj"] = proj
        d["look_hit"] = HIT[fid]
        ev = effect_value(d)
        if tier == 1:
            ref[0] = ev / cost
            prev_ev[""] = ev
        else:
            key = path if tier > 2 else ""
            gain = ev - prev_ev["" if tier == 3 else key]
            floor = int(-(-gain // (MARGINAL_LIMIT_PM[tier] / 1000.0 * ref[0]))) if gain > 0 else 0
            d["cost"] = max(d["cost"], floor)
            if tier > 2:   # steile Kurve: nie billiger als 120 % der Vorstufe auf dem Weg (Stufe 2 -> 3: Stufe 2)
                d["cost"] = max(d["cost"], (prev_cost[key if tier > 3 else ""] * RISE_MIN_PM + 999) // 1000)
            prev_cost[key if tier > 2 else ""] = d["cost"]
            prev_ev[key] = ev
        out.append((tid, d, name, en))

    make(1, "", t["names"][0], t["en"][0], {"damage": t["damage"], "range": t["range"], "radius": t["radius"], "cooldown": t["cooldown"]},
         x1, t["targets"], 0)
    t2 = dict(LIN)
    t2.update(t["t2"])
    x2 = dict(x1)
    x2.update(t["x2"])
    s2 = {"damage": scaled(t["damage"], t2["dmg"]), "cooldown": scaled(t["cooldown"], t2["cd"]), "range": t["range"] + t2["rng"],
          "radius": t["radius"] + (t2.get("rad", 0) if t["radius"] > 0 else 0)}
    make(2, "", t["names"][1], t["en"][1], s2, x2, t["targets"], 1)
    cur = {p: dict(x2) for p in t["paths"]}
    for i in range(3):
        tier = 3 + i
        for pi, (path, pd) in enumerate(t["paths"].items()):
            x = cur[path]
            for k, v in pd["x"].items():
                x[k] = v[i]
            s = {"damage": scaled(t["damage"], pd["dmg"][i]), "cooldown": scaled(t["cooldown"], pd["cd"][i]),
                 "range": t["range"] + pd["rng"][i], "radius": t["radius"] + (pd["rad"][i] if t["radius"] > 0 else 0)}
            tg = "both" if (t["targets"] == "both" or (pd["air"] > 0 and tier >= pd["air"])) else "ground"
            make(tier, path, "%s %s" % (pd["de"], ROMAN[tier]), "%s %s" % (pd["en"], ROMAN[tier]), s, dict(x), tg, 2 + i * 2 + pi)
    for i in range(3):   # Meisterstufen 6-8 (Fortsetzung je Pfad ab Stufe 5)
        tier = 6 + i
        for pi, (path, pd) in enumerate(t["paths"].items()):
            x = cur[path]
            mde, men, mx = master[path]
            for k, v in mx.items():
                x[k] = v[i]
            if x.get("chain", 0) > 0:
                x.setdefault("chain_range", 2000)
            cd5 = max(500, pd["cd"][2] * M_CD[i] // 1000)
            s = {"damage": 0, "cooldown": max(scaled(t["cooldown"], cd5), (t["cooldown"] + 1) // 2),
                 "range": t["range"] + pd["rng"][2] + M_RNG[i],
                 "radius": t["radius"] + (pd["rad"][2] + M_RAD[i] if t["radius"] > 0 else 0)}
            # Schaden kalibrieren: kleinster ganzzahliger Schaden, dessen EW den Gewinn M_EFF_PM * Neukauf-EW je Gold der Faktor-Kosten erreicht
            base_cost = max(1, (t["cost"] * COST_FACTORS_PM[tier - 1] * t["paths"][path]["cost"] + 500_000) // 1_000_000)
            want = prev_ev[path] + M_EFF_PM[i] / 1000.0 * ref[0] * base_cost
            lo = (scaled(t["damage"], pd["dmg"][2]) if i == 0 else prev_dmg[path]) + 1   # mind. +1: jede Stufe spuerbar
            probe = {"mode": t["mode"], "damage_type": t["damage_type"], "targets": "both" if (t["targets"] == "both" or pd["air"] > 0) else "ground"}
            probe.update(x)
            probe.update({k: s[k] for k in ("cooldown", "range", "radius")})
            cap = max(lo + 1, lo * M_DMG_CAP_PM // 1000)
            dmg = lo
            while dmg < cap:
                probe["damage"] = dmg
                if effect_value(probe) >= want:
                    break
                dmg += 1
            s["damage"] = dmg
            prev_dmg[path] = dmg
            tg = "both" if (t["targets"] == "both" or pd["air"] > 0) else "ground"
            nm = ("%s %s" % (pd["de"], ROMAN[tier]), "%s %s" % (pd["en"], ROMAN[tier])) if tier < 8 else (mde, men)
            make(tier, path, nm[0], nm[1], s, dict(x), tg, 8 + i * 2 + pi)
    return out


def write_csv(rows: dict) -> None:
    with open(CSV, encoding="utf-8", newline="") as f:
        existing = list(csv.reader(f))
    have = {r[0]: i for i, r in enumerate(existing) if r}
    add = []
    for de, en in rows.items():
        if de in have:
            existing[have[de]] = [de, de, en]
        else:
            add.append([de, de, en])
    with open(CSV, "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerows(existing + add)


def main() -> None:
    names_en = {}
    written = set()
    for fid, fdef in FACTIONS.items():
        for ti, t in enumerate(fdef["towers"]):
            for tid, d, de, en in tower_defs(fid, fdef, ti, t):
                names_en[de] = en
                path = os.path.join(OUT, tid + ".json")
                written.add(os.path.abspath(path))
                with open(path, "w", encoding="utf-8") as f:
                    json.dump(d, f, ensure_ascii=False)
                    f.write("\n")
    for fid in FACTIONS:   # veraltete Dateien (z.B. frueheres <typ>_3.json) entfernen
        for p in glob.glob(os.path.join(OUT, fid + "_*.json")):
            if os.path.abspath(p) not in written:
                os.remove(p)
    if "--csv" in sys.argv:
        write_csv(names_en)
    else:
        for de, en in names_en.items():
            print("%s,%s,%s" % (de, de, en))


if __name__ == "__main__":
    main()
