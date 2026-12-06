class_name SimWorld
extends SimBase
## Deterministische Simulation (ADR-0004/0005/0008/0016). Kennt keine Nodes.
## Ablauf pro Tick: Commands dieses Ticks (sortiert) -> Phase 1: alle Nicht-Gebäude (Director, Gegner)
## in id-Reihenfolge -> Gegner-Raster bauen -> Phase 2: Türme in id-Reihenfolge (zielen auf das
## Raster, d.h. auf die Positionen NACH der Bewegung) -> Aufräumen (nur wenn etwas gestorben ist) -> tick++.
## Maze-TD: Türme sind Hindernisse, Gegner folgen dem kürzesten freien Weg (Flowfield).

## TICKS_PER_SECOND (20; 1 Kachel/s = exakt 50/1000 Kachel pro Tick) erbt SimWorld von SimBase.
const MAX_PLAYERS := 16
## Budget je Spieler und Tick fuer Aktionen, die Wegfelder neu rechnen (Bau-Versuche inkl. abgelehnter, Verkauf), nur fuer
## Commands (#4). Schuetzt alle Peers im Lockstep vor Ablehnungs-Fluten; deterministisch (gleiche Commands -> gleiche Wirkung).
const MAX_FIELD_OPS_PER_TICK := Command.MAX_HEAVY_PER_TICK
## Hoechste Turmstufe (Upgrade in place: Stufe 1 gekauft, 2..5 per UpgradeCommand; ab Stufe 3 Pfad A/B, ADR-0022/0023).
const MAX_TIER := 8
## Erste Meisterstufe (Endgame, ADR-0024): ab hier koennen Definitionen Freischaltbedingungen haben (`unlock_wave`, `unlock_kills`).
const MASTER_TIER := 6
## Erste Stufe mit Spezialisierungspfaden (Stufe 2 -> 3 verlangt die Pfadwahl).
const PATH_TIER := 3

var rng: RngStreams
var entities: Array[SimEntity] = []   ## alle Entities, id aufsteigend (Hash/Snapshot/Darstellung)
var enemies: Array[Enemy] = []        ## Teilmenge: Gegner, id aufsteigend
var buildings: Array[Building] = []   ## Teilmenge: Türme, id aufsteigend
var golds: Array[int] = []            ## Gold je Spieler (Index = player_id)
var roster: Array[int] = []           ## aktive Spieler-ids (Bereit-Abstimmung); Standard: alle Slots, im Koop die Teilnehmer
var ready_flags: Array[int] = []      ## je Slot 0/1: bereit zum Wellenstart (nur Bauphase), wird mit Wellenstart geleert
var factions: Array[String] = []      ## je Slot: gewaehlte Fraktion ("" = neutral/Standardpool rules.shop.pool, sonst rules.factions[].id), Paket E
var relics: Array[String] = []       ## gemeinsame Relikte des Teams (ids aus rules.relics.pool), in Wahlreihenfolge
var relic_offer: Array[String] = []   ## offenes Angebot (1 aus n), leer = keines; jeder Spieler des Rosters darf waehlen
var kills: int = 0
var lives: int = 30                   ## gemeinsame Leben; 0 => Niederlage
var rules: Dictionary = {}
var map: MapDef
var director: WaveDirector
var shop_defs: Dictionary = {}     ## id -> Turmdefinition (data/shop)
## Nur Darstellung (wie `fired`): Ereignisse dieses Ticks als Dictionaries {"type": "enemy_died"|"enemy_reached_goal"|
## "wave_started"|"wave_cleared"|"build_rejected"|"tower_built"|"tower_sold", ...}. Wird zu Beginn von step() geleert,
## nicht im Hash, nicht im Snapshot.
## (`tick`, `run_seed`, `fired`, `events` kommen aus SimBase; events = enemy_died|enemy_reached_goal|wave_started|... )

var data_err := ""                    ## Grund, falls setup() die Daten abgelehnt hat (dann ist die Welt unbrauchbar)
var _fac_by_id: Dictionary = {}       ## Fraktions-id -> Definition (rules.factions), aus den Regeln abgeleitet (nicht im Hash)
var _tier_index: Dictionary = {}      ## "typ|stufe|pfad" -> Shop-id (Upgrade)
var _field_ops: Dictionary = {}       ## Spieler -> Anzahl wegrechnender Aktionen in diesem Tick (nicht im Hash/Snapshot)
var _next_id: int = 1
var _pending: Dictionary = {}  # tick -> Array[Command]
var _building_cells: Dictionary = {}  # Vector2i -> id
var _actors: Array[SimEntity] = []    ## Nicht-Gebäude (Director, Gegner), id aufsteigend
var _by_id: Dictionary = {}           ## id -> Entity
var _dirty := false                   ## mindestens ein Entity ist gestorben => aufräumen
const GRID_CELL := 4 * Fx.ONE         ## Kantenlänge einer Rasterzelle (4 Kacheln)
var _grid_w := 0
var _grid_h := 0
var _grid_start := PackedInt32Array() ## Counting-Sort-Offsets je Zelle (Länge Zellen + 1)
var _grid_items: Array[Enemy] = []    ## lebende Gegner, nach Zelle sortiert
var _content_hash := 0

func _init(p_seed: int) -> void:
	run_seed = p_seed
	rng = RngStreams.new(p_seed)

## Spiel aus Regeldaten aufbauen (data/rules.json): Karte (Checkpoints aus dem Seed), Startwerte, Wellen.
## Gibt false zurueck (Welt bleibt leer/unbrauchbar, `data_err` gesetzt), wenn die Daten ungueltig sind (#6).
func setup(p_rules: Dictionary, p_shop: Dictionary = {}) -> bool:
	data_err = data_error(p_rules, p_shop)
	if data_err != "":
		push_error("Ungueltige Spieldaten: " + data_err)
		return false
	rules = p_rules
	_content_hash = 0
	shop_defs = p_shop
	map = MapDef.generate(rng, rules["map"])
	golds.clear()
	roster.clear()
	ready_flags.clear()
	relics.clear()
	relic_offer.clear()
	factions.clear()
	_fac_by_id.clear()
	for fd in rules.get("factions", []):
		_fac_by_id[fd["id"]] = fd
	_tier_index.clear()
	for id in shop_defs:
		_tier_index[_tkey(shop_defs[id]["type"], shop_defs[id]["tier"], shop_defs[id].get("path", ""))] = id
	for p in int(rules["players"]):
		golds.append(rules["start_gold"])
		roster.append(p)
		ready_flags.append(0)
		factions.append("")
	lives = rules["lives"]
	director = add_entity(WaveDirector.new(rules["wave"], rules["enemy_types"])) as WaveDirector
	assign_areas()   # Zonen sind eine Funktion von Seed + Roster; setup() und from_dict muessen identische Zonen ergeben (#50)
	return true

## Prueft Daten auf Ueberlauf-Obergrenzen (Fixed-Point-Sicherheit, ADR-0008) und Struktur. Gibt "" zurueck, wenn
## alles passt, sonst die erste Verletzung.
static func data_error(p_rules: Dictionary, p_shop: Dictionary) -> String:
	var shape := _shape_error(p_rules, p_shop)
	if shape != "":
		return shape
	var checks: Array = []   # [Pfad, Wert, ist_promille]
	for sec in ["wave"]:
		var d: Dictionary = p_rules.get(sec, {})
		for k in d:
			if d[k] is int:
				checks.append(["%s.%s" % [sec, k], d[k], str(k).ends_with("_permille")])
	for t in p_rules["enemy_types"]:
		for k in t:
			if t[k] is int:
				checks.append(["enemy_types.%s.%s" % [t["id"], k], t[k], str(k).ends_with("_permille")])
	for k in ["start_gold", "lives", "sell_permille", "players"]:
		checks.append([k, p_rules[k], k.ends_with("_permille")])
	for id in p_shop:
		var sd: Dictionary = p_shop[id]
		for k in sd:
			if sd[k] is int:
				var cap := Building.RANGE_CAP if k in ["range", "radius"] else Fx.SAT
				if k in ["range", "radius"] and sd[k] > cap:
					return "shop.%s.%s > %d" % [id, k, cap]
				checks.append(["shop.%s.%s" % [id, k], sd[k], str(k).ends_with("_permille")])
	for c in checks:
		var v: int = c[1]
		if v < 0 or v > Fx.SAT:
			return "%s ausserhalb [0, 2^40]: %d" % [c[0], v]
		if c[2] and v >= Fx.PERMILLE_MAX:
			return "%s (Promille) >= 2^22: %d" % [c[0], v]
	return ""

## Pflichtfelder (Typ int bzw. String) aller Regel-/Shop-Daten, die die Sim liest, plus sinnvolle Obergrenzen
## gegen Zeit-/Speicherbomben (Schleifen ueber Gegnerzahl/Kartenmasse). Gibt "" oder die erste Verletzung zurueck.
const _RULE_INTS := {
	"map": {"width": [8, 200], "height": [8, 200], "zone_radius": [0, 20]},
	"wave": {"first_build_ticks": [1, Fx.SAT], "build_ticks": [1, Fx.SAT], "spawn_gap_ticks": [0, 1 << 20],
		"hp0": [1, Fx.SAT], "hp_growth_permille": [0, Fx.SAT], "boss_every": [0, 1 << 20], "win_wave": [1, 1 << 20]},
}
## Optionale Wave-Werte (ganzzahlig, mit Bereich): HP-Zuschlag je zusaetzlichem Koop-Spieler in Promille (Gegnerstaerke ~ Spielerzahl).
const _WAVE_OPT_INTS := {"hp_per_player_permille": [0, 5000]}
const _TYPE_INTS := {"hp_permille": [1, Fx.SAT], "speed": [1, 1 << 20], "gold": [0, Fx.SAT], "damage": [0, Fx.SAT],
	"armor_permille": [0, 999], "count": [1, 100000]}
const _SHOP_INTS := ["cost", "cooldown"]
const _SHOP_TARGETS := ["ground", "both"]
const _SHOP_DAMAGE_TYPES := ["physical", "magic"]
const _SHOP_CATEGORIES := ["single", "splash", "slow", "special"]
const _SHOP_FACTIONS := ["", "elves", "humans", "orcs", "undead"]   ## "" = neutral (Standardpool), sonst Fraktion (Paket E)
const _SHOP_PATHS := ["", "a", "b"]   ## "" = linear (Stufe 1-2 und neutrale Tuerme), a/b = Spezialisierungspfad (ab Stufe 3)
const _SHOP_MODES := ["single", "area", "slow", "poison", "stone"]
## Optionale Turm-Effektwerte mit Bereich (Verlangsamung, Gift).
const _SHOP_OPT_INTS := {"slow_permille": [0, 900], "slow_ticks": [0, 1 << 16], "poison_dmg": [0, Fx.SAT], "poison_ticks": [0, 1 << 16],
	# Fraktions-Spezialeffekte (Paket E): Ruestungsdurchschlag, Luftbonus, Hinrichtung, Kettenschaden, Kopfgeld
	"armor_pierce_permille": [0, 1000], "air_bonus_permille": [0, 100000], "execute_below_permille": [0, 1000],
	"execute_bonus_permille": [0, 100000], "chain": [0, 8], "chain_range": [0, 1000000], "chain_permille": [0, 1000],
	"kill_bonus": [0, Fx.SAT],
	# Meisterstufen (ADR-0024): Mehrfachschuss, Verlangsamungs-Aura, Kopfgeld in Promille des Kill-Golds, Freischaltbedingungen
	"multi": [0, 8], "aura_slow_permille": [0, 900], "kill_bonus_permille": [0, 100000],
	"unlock_wave": [0, 100000], "unlock_kills": [0, 1 << 30]}
const _SHOP_SPRITES := ["single", "area", "gold_gen", "exp_gen"]   ## vorhandene Turm-Sprites (Look, nur Anzeige)
const _SHOP_HEADS := ["single", "area"]
## Fraktions-Gold (Paket E): Faktoren in Promille und Startbonus.
const _FACTION_INTS := {"kill_gold_permille": [0, 10000], "round_bonus_permille": [0, 10000], "start_gold_bonus": [0, 1 << 30]}
## Oekonomie (PO-Wunsch): Kill-Gold waechst linear mit der Welle (Promille des Basiswerts je Welle), Rundenbonus je Spieler.
const _ECONOMY_INTS := {"kill_gold_growth_permille": [0, 100000], "round_bonus_base": [0, 1 << 30], "round_bonus_per_wave": [0, 1 << 30]}
const _TOP_RULE_INTS := {"players": [1, MAX_PLAYERS], "start_gold": [0, Fx.SAT], "lives": [1, Fx.SAT], "sell_permille": [0, 1000]}

static func _shape_error(p_rules: Dictionary, p_shop: Dictionary) -> String:
	for k in _TOP_RULE_INTS:
		var tv = p_rules.get(k)
		if not tv is int:
			return "rules.%s fehlt/kein int" % k
		if tv < _TOP_RULE_INTS[k][0] or tv > _TOP_RULE_INTS[k][1]:
			return "rules.%s ausserhalb [%d, %d]" % [k, _TOP_RULE_INTS[k][0], _TOP_RULE_INTS[k][1]]
	if p_rules.has("relics"):
		var rc = p_rules["relics"]
		if not (rc is Dictionary and rc.get("every") is int and rc.get("choices") is int and rc.get("pool") is Array
				and rc["every"] >= 0 and rc["every"] <= 1000 and rc["choices"] >= 1 and rc["choices"] <= 8 and rc["pool"].size() <= 64):
			return "rules.relics ungueltig"
		var rids := {}
		for r in rc["pool"]:
			if not (r is Dictionary and r.get("id") is String and not rids.has(r["id"]) and r.get("effect") in ["gold", "damage", "range", "lives"]
					and r.get("value") is int and r["value"] >= 0 and r["value"] <= 10000):
				return "rules.relics.pool: ungueltiger Eintrag"
			rids[r["id"]] = true
	if not p_rules.get("economy") is Dictionary:
		return "rules.economy fehlt"
	for k in _ECONOMY_INTS:
		var ev = p_rules["economy"].get(k)
		if not (ev is int and ev >= _ECONOMY_INTS[k][0] and ev <= _ECONOMY_INTS[k][1]):
			return "rules.economy.%s fehlt/ungueltig" % k
	for sec in _RULE_INTS:
		if not p_rules.get(sec) is Dictionary:
			return "rules.%s fehlt" % sec
		for k in _RULE_INTS[sec]:
			var v = p_rules[sec].get(k)
			if not v is int:
				return "rules.%s.%s fehlt/kein int" % [sec, k]
			if v < _RULE_INTS[sec][k][0] or v > _RULE_INTS[sec][k][1]:
				return "rules.%s.%s ausserhalb [%d, %d]" % [sec, k, _RULE_INTS[sec][k][0], _RULE_INTS[sec][k][1]]
	for k in _WAVE_OPT_INTS:
		if p_rules["wave"].has(k):
			var ov = p_rules["wave"][k]
			if not (ov is int and ov >= _WAVE_OPT_INTS[k][0] and ov <= _WAVE_OPT_INTS[k][1]):
				return "rules.wave.%s ungueltig" % k
	var m: Dictionary = p_rules["map"]
	for k in ["spawn", "goal"]:
		if not _is_cell(m.get(k), m["width"], m["height"]):
			return "rules.map.%s ungueltig" % k
	var rk = m.get("rocks")   # natuerliche Felsen (optional; wenn vorhanden, strikt geprueft)
	if rk != null:
		if not rk is Dictionary:
			return "rules.map.rocks ungueltig"
		var lim := mini(m["width"], m["height"])
		var spec := {"walls": [0, 32], "wall_min": [1, lim - 1], "wall_max": [1, lim - 1], "gap": [0, 8], "blobs": [0, 64], "blob_max": [1, mini(8, lim)]}
		for k in spec:
			if not (rk.get(k) is int and rk[k] >= spec[k][0] and rk[k] <= spec[k][1]):
				return "rules.map.rocks.%s fehlt/ausserhalb" % k
		if rk["wall_min"] > rk["wall_max"] or rk["gap"] + 2 > rk["wall_min"]:
			return "rules.map.rocks: wall_min/wall_max/gap unstimmig"
	var ar = m.get("areas")   # Koop-Bauzonen (optional)
	if ar != null:
		if not (ar is Dictionary and ar.get("layout") in ["stripes", "quadrants"] and ar.get("min_cells") is int
				and ar["min_cells"] >= 0 and ar["min_cells"] <= 1 << 20):
			return "rules.map.areas ungueltig (layout stripes|quadrants, min_cells)"
	var regions = m.get("checkpoint_regions")
	if not (regions is Array and regions.size() >= 1 and regions.size() <= 8):
		return "rules.map.checkpoint_regions: 1..8 Regionen"
	for r in regions:
		if not (r is Array and r.size() == 4):
			return "rules.map.checkpoint_regions: Region braucht 4 Werte"
		for v in r:
			if not v is int:
				return "rules.map.checkpoint_regions: kein int"
		if not (r[0] >= 0 and r[1] >= 0 and r[0] <= r[2] and r[1] <= r[3] and r[2] < m["width"] and r[3] < m["height"]):
			return "rules.map.checkpoint_regions: Region ausserhalb des Feldes"
	var types = p_rules.get("enemy_types")
	if not (types is Array and not types.is_empty() and types.size() <= 64):
		return "rules.enemy_types fehlt"
	var ids := {}
	for t in types:
		if not (t is Dictionary and t.get("id") is String and not ids.has(t["id"])):
			return "rules.enemy_types: ungueltige/doppelte id"
		ids[t["id"]] = true
		for k in _TYPE_INTS:
			if not t.get(k) is int:
				return "rules.enemy_types.%s.%s fehlt/kein int" % [t["id"], k]
			if t[k] < _TYPE_INTS[k][0] or t[k] > _TYPE_INTS[k][1]:
				return "rules.enemy_types.%s.%s ausserhalb [%d, %d]" % [t["id"], k, _TYPE_INTS[k][0], _TYPE_INTS[k][1]]
		if t.has("gap_ticks") and not (t["gap_ticks"] is int and t["gap_ticks"] >= 0 and t["gap_ticks"] <= 1 << 20):
			return "rules.enemy_types.%s.gap_ticks ungueltig" % t["id"]
	for t in types:
		if t.has("flying") and not t["flying"] is bool:
			return "rules.enemy_types.%s.flying kein bool" % t["id"]
	var w: Dictionary = p_rules["wave"]
	if w.has("air_every"):
		if not (w["air_every"] is int and w["air_every"] >= 0 and w["air_every"] <= 1 << 20):
			return "rules.wave.air_every ungueltig"
		if w["air_every"] > 0:
			var air_ok := false
			for t in types:
				if t["id"] == w.get("air_type") and t.get("flying", false) == true:
					air_ok = true
			if not air_ok:
				return "rules.wave.air_type: kein fliegender Typ"
	var cyc = w.get("cycle")
	if not (cyc is Array and not cyc.is_empty() and cyc.size() <= 64):
		return "rules.wave.cycle fehlt"
	for c in cyc:
		if not (c is String and ids.has(c)):
			return "rules.wave.cycle: unbekannter Typ"
	if not (w.get("boss_type") is String and ids.has(w["boss_type"])):
		return "rules.wave.boss_type unbekannt"
	var kinds := {}
	for id in p_shop:
		var sd = p_shop[id]
		if not (id is String and sd is Dictionary and sd.get("id") == id and sd.get("kind") == "tower"):
			return "shop.%s: id/kind ungueltig" % str(id).left(32)
		for k in _SHOP_INTS:
			if not sd.get(k) is int:
				return "shop.%s.%s fehlt/kein int" % [id, k]
		if not (sd.get("mode") in _SHOP_MODES and sd.get("damage") is int and sd.get("range") is int and sd.get("radius") is int):
			return "shop.%s: Turmfelder fehlen" % id
		if not (sd.get("type") is String and sd["type"] != "" and sd["type"].length() <= 32 and sd.get("tier") is int
				and sd["tier"] >= 1 and sd["tier"] <= MAX_TIER and sd.get("buyable") is bool):
			return "shop.%s: type/tier/buyable fehlen" % id
		if sd.has("targets") and not (sd["targets"] is String and sd["targets"] in _SHOP_TARGETS):
			return "shop.%s.targets ungueltig (ground|both)" % id
		for fk in [["damage_type", _SHOP_DAMAGE_TYPES], ["category", _SHOP_CATEGORIES], ["faction", _SHOP_FACTIONS]]:
			if sd.has(fk[0]) and not (sd[fk[0]] is String and sd[fk[0]] in fk[1]):
				return "shop.%s.%s ungueltig" % [id, fk[0]]
		for k in _SHOP_OPT_INTS:
			if sd.has(k) and not (sd[k] is int and sd[k] >= _SHOP_OPT_INTS[k][0] and sd[k] <= _SHOP_OPT_INTS[k][1]):
				return "shop.%s.%s ungueltig" % [id, k]
		if (sd.get("unlock_wave", 0) > 0 or sd.get("unlock_kills", 0) > 0) and sd["tier"] < MASTER_TIER:
			return "shop.%s: Freischaltbedingungen gibt es erst ab Stufe %d" % [id, MASTER_TIER]
		if sd.get("chain", 0) > 0 and not (sd.get("chain_range", 0) > 0 and sd.get("chain_permille", 0) > 0):
			return "shop.%s: chain braucht chain_range/chain_permille" % id
		if sd.get("execute_below_permille", 0) > 0 and sd.get("execute_bonus_permille", 0) <= 0:
			return "shop.%s: execute_below_permille braucht execute_bonus_permille" % id
		if sd.has("look_sprite") and not (sd["look_sprite"] is String and sd["look_sprite"] in _SHOP_SPRITES):
			return "shop.%s.look_sprite ungueltig" % id
		if sd.has("look_head") and not (sd["look_head"] is String and sd["look_head"] in _SHOP_HEADS):
			return "shop.%s.look_head ungueltig" % id
		if sd.has("look_tint") and not (sd["look_tint"] is String and sd["look_tint"].length() == 7 and sd["look_tint"][0] == "#"
				and sd["look_tint"].substr(1).is_valid_hex_number()):
			return "shop.%s.look_tint ungueltig (#rrggbb)" % id
		if sd["mode"] == "slow" and not (sd.get("slow_permille") is int and sd.get("slow_ticks") is int):
			return "shop.%s: slow_permille/slow_ticks fehlen" % id
		if sd["mode"] == "poison" and not (sd.get("poison_dmg") is int and sd.get("poison_ticks") is int):
			return "shop.%s: poison_dmg/poison_ticks fehlen" % id
		if sd.has("path") and not (sd["path"] is String and sd["path"] in _SHOP_PATHS):
			return "shop.%s.path ungueltig (a|b|leer)" % id
		if sd.get("path", "") != "" and sd["tier"] < PATH_TIER:
			return "shop.%s: Pfade gibt es erst ab Stufe %d" % [id, PATH_TIER]
		var tk := _tkey(sd["type"], sd["tier"], sd.get("path", ""))
		if kinds.has(tk):
			return "shop.%s: Typ/Stufe doppelt" % id
		kinds[tk] = true
		if sd["tier"] > 1 and sd["buyable"]:
			return "shop.%s: Upgrade-Stufen sind nicht kaufbar" % id
	for id in p_shop:   # Upgrade-Kette: Stufe n > 1 braucht Stufe n-1 desselben Typs (Pfad: eigener Pfad); Stufe 1 ist kaufbar (ADR-0022/0023)
		var sd2: Dictionary = p_shop[id]
		var pth: String = sd2.get("path", "")
		if sd2["tier"] > 1:
			var prev_path := pth if sd2["tier"] > PATH_TIER else ""
			if not kinds.has(_tkey(sd2["type"], sd2["tier"] - 1, prev_path)):
				return "shop.%s: Vorstufe fehlt" % id
			var prev: Dictionary = p_shop[_find_def(p_shop, sd2["type"], sd2["tier"] - 1, prev_path)]
			if prev.get("targets", "ground") == "both" and sd2.get("targets", "ground") != "both":
				return "shop.%s: Upgrade darf die Zielart nicht verengen (Luft)" % id
		if pth != "":
			var other := "b" if pth == "a" else "a"
			if not kinds.has(_tkey(sd2["type"], sd2["tier"], other)):
				return "shop.%s: Pfad %s braucht Pfad %s derselben Stufe" % [id, pth, other]
			if kinds.has(_tkey(sd2["type"], sd2["tier"], "")):
				return "shop.%s: Stufe ist gleichzeitig linear und verzweigt" % id
		if sd2["tier"] == 1 and not sd2["buyable"]:
			return "shop.%s: Stufe 1 muss kaufbar sein" % id
	var ferr := _factions_error(p_rules, p_shop)
	if ferr != "":
		return ferr
	var dr = p_rules.get("shop")   # Neutraler Pool (Slots ohne Fraktion) und Steindefinition
	if not (dr is Dictionary and dr.get("pool") is Array and dr["pool"].size() >= 1 and dr["pool"].size() <= 16 and dr.get("stone") is String):
		return "rules.shop ungueltig"
	for pid in dr["pool"]:
		if not (pid is String and p_shop.has(pid) and p_shop[pid]["tier"] == 1 and p_shop[pid]["mode"] != "stone" and p_shop[pid]["buyable"]):
			return "rules.shop.pool: unbekannter, nicht kaufbarer oder ungueltiger Turm"
	if int(w.get("air_every", 0)) > 0:   # Flieger brauchen Luftabwehr: Pool muss einen Turm mit targets=both enthalten (#52)
		var has_aa := false
		for pid in dr["pool"]:
			has_aa = has_aa or p_shop[pid].get("targets", "ground") == "both"
		if not has_aa:
			return "rules.shop.pool: air_every > 0 braucht mindestens einen Turm mit targets=both"
	if not (p_shop.has(dr["stone"]) and p_shop[dr["stone"]]["mode"] == "stone" and p_shop[dr["stone"]]["buyable"]):
		return "rules.shop.stone: keine kaufbare Steindefinition"
	return ""

## Fraktionen (rules.factions, optional): eindeutige id, Gold-Faktoren, Pool aus Stufe-1-Tuerme der eigenen Fraktion mit
## mindestens zwei Flugabwehr-Typen (targets=both, verschiedene Kategorien).
static func _factions_error(p_rules: Dictionary, p_shop: Dictionary) -> String:
	var fcs = p_rules.get("factions")
	if fcs == null:
		return ""
	if not (fcs is Array and fcs.size() <= 8):
		return "rules.factions ungueltig"
	var seen := {}
	for f in fcs:
		if not (f is Dictionary and f.get("id") is String and f["id"] != "" and f["id"] in _SHOP_FACTIONS and not seen.has(f["id"])):
			return "rules.factions: ungueltige/doppelte id"
		seen[f["id"]] = true
		if not (f.get("name") is String and f.get("text", "") is String):
			return "rules.factions.%s: name/text fehlen" % f["id"]
		for k in _FACTION_INTS:
			if not (f.get(k) is int and f[k] >= _FACTION_INTS[k][0] and f[k] <= _FACTION_INTS[k][1]):
				return "rules.factions.%s.%s fehlt/ausserhalb" % [f["id"], k]
		var pool = f.get("pool")
		if not (pool is Array and pool.size() >= 1 and pool.size() <= 16):
			return "rules.factions.%s.pool ungueltig" % f["id"]
		var in_pool := {}
		for pid in pool:
			if not (pid is String and p_shop.has(pid) and not in_pool.has(pid) and p_shop[pid]["tier"] == 1
					and p_shop[pid]["mode"] != "stone" and p_shop[pid]["buyable"] and p_shop[pid].get("faction", "") == f["id"]):
				return "rules.factions.%s.pool: unbekannter Turm, nicht Stufe 1/kaufbar oder falsche Fraktion" % f["id"]
			in_pool[pid] = true
		var air_cats := {}   # Flugabwehr (PO): mindestens zwei Turmtypen mit Luftziel in verschiedenen Kategorien
		for pid in pool:
			if p_shop[pid].get("targets", "ground") == "both":
				air_cats[p_shop[pid].get("category", "")] = true
		if air_cats.size() < 2:
			return "rules.factions.%s.pool: mindestens zwei Luftziel-Typen (targets=both) verschiedener Kategorien noetig" % f["id"]
	return ""

static func _tkey(type_id: String, tier: int, path: String) -> String:
	return "%s|%d|%s" % [type_id, tier, path]

static func _find_def(p_shop: Dictionary, type_id: String, tier: int, path: String) -> String:
	for id in p_shop:
		if p_shop[id]["type"] == type_id and p_shop[id]["tier"] == tier and p_shop[id].get("path", "") == path:
			return id
	return ""

## Fraktions-Id -> Definition aus rules ("" = neutral/unbekannt: leeres Dictionary).
static func faction_in(p_rules: Dictionary, fid: String) -> Dictionary:
	for f in p_rules.get("factions", []):
		if f["id"] == fid:
			return f
	return {}

## Kaufpool einer Fraktion (Stufe-1-Tuerme; Fallback und neutral: rules.shop.pool).
static func pool_in(p_rules: Dictionary, fid: String) -> Array:
	var f := faction_in(p_rules, fid)
	return f["pool"] if not f.is_empty() else p_rules["shop"]["pool"]

static func _is_cell(v: Variant, w: int, h: int) -> bool:
	return v is Array and v.size() == 2 and v[0] is int and v[1] is int and v[0] >= 0 and v[1] >= 0 and v[0] < w and v[1] < h

## Preis eines Turms (fest, aus den Daten).
func price_of(item_id: String) -> int:
	return shop_defs[item_id]["cost"]

func gold_of(player: int) -> int:
	return golds[player] if player >= 0 and player < golds.size() else 0

func can_build_at(cell: Vector2i) -> bool:
	return map.is_buildable(cell) and not _building_cells.has(cell)

## Turm kaufen und bauen (Gold, ADR-0022). Gibt "" bei Erfolg zurueck, sonst den Ablehnungsgrund ("invalid", "gold", "occupied", "enemy",
## "blocked", "rock" = natuerlicher Fels, "area" = fremder Bereich (Koop-Bauzonen), "phase" = nur in der Bauphase, "budget" = zu viele
## Wegberechnungen in diesem Tick, "unavailable" = nur mit `from_command`: Turm ist nicht kaufbar bzw. gehoert nicht zur Fraktion des
## Spielers); bei Ablehnung wird nichts veraendert und das Event "build_rejected" erzeugt.
## "blocked": nach dem Bau gaebe es keinen Weg Spawn -> Checkpoints -> Ziel mehr (oder ein Gegner waere eingeschlossen).
func try_build(player: int, item_id: String, cell: Vector2i, from_command := false) -> String:
	var reason := _build_check(player, item_id, cell, false, from_command)
	if reason == "":
		var def: Dictionary = shop_defs[item_id]
		golds[player] -= def["cost"]
		place_building(def, cell, player)   # Hindernis + Felder schon in _build_check
		events.append({"type": "tower_built", "player": player, "cell": cell, "item": item_id})
		return ""
	events.append({"type": "build_rejected", "player": player, "cell": cell, "item": item_id, "reason": reason})
	return reason

## Wie try_build, aber rein lesend (keine Aenderung, kein Event): gibt "" zurueck, wenn der Bau jetzt gelingen wuerde,
## sonst den Ablehnungsgrund. Fuer Geisterbild/Vorschau der UI (`as_command`: wie ein Spieler-Command pruefen).
func preview_build(player: int, item_id: String, cell: Vector2i, as_command := false) -> String:
	return _build_check(player, item_id, cell, true, as_command)

## Kaufbare Turm-ids des Spielers in Anzeigereihenfolge: Turmtypen seiner Fraktion (bzw. neutraler Pool), dann der Stein.
func shop_items(player: int) -> Array[String]:
	var ids: Array[String] = []
	for id in pool_of(player):
		ids.append(id)
	ids.append(rules["shop"]["stone"])
	return ids

func _build_check(player: int, item_id: String, cell: Vector2i, dry := false, from_command := false) -> String:
	var def: Dictionary = shop_defs.get(item_id, {})
	if def.is_empty() or player < 0 or player >= golds.size() or not map.in_bounds(cell) or map.is_zone(cell):
		return "invalid"
	if not in_build_phase():
		return "phase"
	if from_command and not (def.get("buyable", false) and shop_items(player).has(item_id)):
		return "unavailable"
	if map.is_rock(cell):
		return "rock"
	if not map.area_allows(player, cell):
		return "area"
	if _building_cells.has(cell) or map.is_solid(cell):
		return "occupied"
	if golds[player] < def["cost"]:
		return "gold"
	for e in enemies:
		if e.alive and not e.flying and (e.cur == cell or e.nxt == cell):
			return "enemy"
	if dry:
		return "" if map.can_block(cell, _fields_ok) else "blocked"
	if from_command and not _spend_field_op(player):
		return "budget"
	if not map.try_block(cell, _fields_ok):
		return "blocked"
	return ""

## Wegberechnungs-Budget (#4): true, wenn der Spieler in diesem Tick noch eine Aktion frei hat (und verbraucht sie).
func _spend_field_op(player: int) -> bool:
	var n: int = _field_ops.get(player, 0)
	if n >= MAX_FIELD_OPS_PER_TICK:
		return false
	_field_ops[player] = n + 1
	return true

## Bauphase (nur dann darf gebaut/verkauft werden, ADR-0016 Nachtrag, #6).
func in_build_phase() -> bool:
	return director != null and director.in_build_phase()

## Bau-Pruefung (Callback fuer MapDef.try_block): kein lebender Gegner darf von seiner naechsten Kachel
## aus sein aktuelles Teilziel verlieren.
func _fields_ok(f: Array[PackedInt32Array]) -> bool:
	for e in enemies:
		if e.alive and not e.flying and MapDef.field_in(f, e.leg, e.nxt, map.width) < 0:
			return false
	return true

## Platziert das Turm-Entity. Das Hindernis im Raster setzt der Aufrufer (try_build/Restore).
func place_building(def: Dictionary, cell: Vector2i, owner_id: int) -> Building:
	var b := Tower.new(def, cell, owner_id)
	add_entity(b)
	_building_cells[cell] = b.id
	return b

## Eigenen Turm verkaufen. true bei Erfolg. Erstattung: paid * rules.sell_permille / 1000.
func try_sell(player: int, cell: Vector2i, from_command := false) -> bool:
	var b := building_at(cell)
	var reason := ""
	if b == null or not b.alive or b.owner_id != player or player < 0 or player >= golds.size():
		reason = "invalid"
	elif not map.area_allows(player, cell):
		reason = "area"
	elif not in_build_phase():
		reason = "phase"
	elif from_command and not _spend_field_op(player):
		reason = "budget"
	if reason != "":
		events.append({"type": "sell_rejected", "player": player, "cell": cell, "reason": reason})
		return false
	golds[player] = mini(Fx.SAT, golds[player] + Fx.mulpermille(b.paid, rules["sell_permille"]))
	b.alive = false
	note_death()
	_building_cells.erase(cell)
	map.clear_solid(cell)
	events.append({"type": "tower_sold", "player": player, "cell": cell, "refund": Fx.mulpermille(b.paid, rules["sell_permille"])})
	return true

## Fraktion eines Slots ("" = neutral).
func faction_of(player: int) -> String:
	return factions[player] if player >= 0 and player < factions.size() else ""

## Kaufpool des Spielers (Stufe-1-Tuerme seiner Fraktion, sonst `rules.shop.pool`).
func pool_of(player: int) -> Array:
	var f: Dictionary = _fac_by_id.get(faction_of(player), {})
	return f["pool"] if not f.is_empty() else rules["shop"]["pool"]

## Fraktionswahl der Spieler `ids` setzen (`facs[i]` gehoert zu `ids[i]`), nur vor dem ersten Tick, alles oder nichts.
## Unbekannte Fraktionen (nicht "" und nicht in rules.factions) lehnen die ganze Wahl ab (false). Der Startgold-Bonus
## der Fraktion wird gutgeschrieben (ein frueherer Bonus abgezogen).
func set_factions(ids: Array, facs: Array) -> bool:
	if tick != 0 or ids.size() != facs.size():
		return false
	var seen := {}
	for i in ids.size():
		var p = ids[i]
		var f = facs[i]
		if not (p is int and p >= 0 and p < golds.size() and not seen.has(p) and f is String and (f == "" or _fac_by_id.has(f))):
			return false
		seen[p] = true
	for i in ids.size():
		var p: int = ids[i]
		var old: Dictionary = _fac_by_id.get(factions[p], {})
		var nw: Dictionary = _fac_by_id.get(facs[i], {})
		golds[p] = clampi(golds[p] - int(old.get("start_gold_bonus", 0)) + int(nw.get("start_gold_bonus", 0)), 0, Fx.SAT)
		factions[p] = facs[i]
	return true

## Gold gutschreiben (Kopfgeld u.a.), gedeckelt.
func grant_gold(player: int, amount: int) -> void:
	if player >= 0 and player < golds.size():
		golds[player] = mini(Fx.SAT, golds[player] + amount)

## Stufe+1-Definition zu einer Shop-id ("" = hoechste Stufe/ungueltiger Pfad). `path` ("a"/"b") waehlt bei Stufe 2 -> 3 den
## Spezialisierungspfad (dauerhaft); auf einem Pfad ist nur der eigene Pfad (oder "") erlaubt, linear nur "".
func next_tier_id(def_id: String, path := "") -> String:
	var d: Dictionary = shop_defs.get(def_id, {})
	if d.is_empty():
		return ""
	var t: int = int(d["tier"]) + 1
	var own: String = d.get("path", "")
	if own != "":
		return _tier_index.get(_tkey(d["type"], t, own), "") if (path == "" or path == own) else ""
	var lin: String = _tier_index.get(_tkey(d["type"], t, ""), "")
	if lin != "":
		return lin if path == "" else ""
	return _tier_index.get(_tkey(d["type"], t, path), "") if path != "" else ""

## Moegliche Pfadwahl der naechsten Verbesserung: [""] = linear, ["a","b"] = Verzweigung, [] = hoechste Stufe.
func upgrade_paths(def_id: String) -> Array[String]:
	var out: Array[String] = []
	var d: Dictionary = shop_defs.get(def_id, {})
	if d.is_empty():
		return out
	if next_tier_id(def_id) != "":
		out.append("")
		return out
	for p in ["a", "b"]:
		if next_tier_id(def_id, p) != "":
			out.append(p)
	return out

## Preis der naechsten Stufe des Turms auf `cell` (-1 = kein Upgrade moeglich / Pfad fehlt oder falsch).
func upgrade_cost(cell: Vector2i, path := "") -> int:
	var b := building_at(cell)
	if b == null or not b.alive:
		return -1
	var nid := next_tier_id(b.def_id, path)
	return shop_defs[nid]["cost"] if nid != "" else -1

## Upgrade in place (ADR-0022/0023): eigener Turm bekommt gegen Gold die naechste Stufe (Daten: `type`/`tier`/`path`, Preis = `cost`
## der naechsten Stufe). Stufe 2 -> 3 verlangt `path` ("a"|"b"), danach bleibt der Turm auf diesem Pfad. Die Kachel bleibt Hindernis,
## die Wege aendern sich nicht (kein Budget). Nur Bauphase und eigener Bereich. Bezahlter Wert (Verkauf) = Summe aller Preise der
## Kette. Gibt "" oder den Ablehnungsgrund zurueck: "invalid", "area", "phase", "max", "path" (Pfad fehlt/falsch), "locked" (Freischaltbedingung, ADR-0024), "gold".
func try_upgrade(player: int, cell: Vector2i, path := "") -> String:
	var reason := _upgrade_check(player, cell, path)
	if reason != "":
		events.append({"type": "upgrade_rejected", "player": player, "cell": cell, "reason": reason})
		return reason
	var old := building_at(cell)
	var nid := next_tier_id(old.def_id, path)
	var ndef: Dictionary = shop_defs[nid]
	golds[player] -= ndef["cost"]
	var nt := Tower.new(ndef, cell, player)
	nt.paid = mini(Fx.SAT, old.paid + ndef["cost"])
	nt.kills = (old as Tower).kills   # der Kill-Zaehler gehoert zum Turm und bleibt beim Verbessern erhalten
	nt._cd_left = mini(old._cd_left, nt.cooldown)
	old.alive = false
	note_death()
	add_entity(nt)
	_building_cells[cell] = nt.id
	events.append({"type": "tower_upgraded", "player": player, "cell": cell, "item": nid, "path": ndef.get("path", "")})
	return ""

## Rein lesende Pruefung (auch fuer die UI): "" = Upgrade jetzt moeglich.
func _upgrade_check(player: int, cell: Vector2i, path := "") -> String:
	var b := building_at(cell)
	if player < 0 or player >= golds.size() or b == null or not b.alive or b.owner_id != player:
		return "invalid"
	if not in_build_phase():
		return "phase"
	if not map.area_allows(player, cell):
		return "area"
	var nid := next_tier_id(b.def_id, path)
	if nid == "":
		return "max" if upgrade_paths(b.def_id).is_empty() else "path"
	if not unlock_unmet(b, nid).is_empty():
		return "locked"
	if golds[player] < shop_defs[nid]["cost"]:
		return "gold"
	return ""

## Freischaltbedingungen der Definition `def_id` (Daten `unlock_wave`/`unlock_kills`): [{"kind": "wave"|"kills", "need": n}, ...]
## in fester Reihenfolge, leer = keine. Rein aus den Daten (fuer Tooltips).
func unlock_requirements(def_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var d: Dictionary = shop_defs.get(def_id, {})
	if int(d.get("unlock_wave", 0)) > 0:
		out.append({"kind": "wave", "need": int(d["unlock_wave"])})
	if int(d.get("unlock_kills", 0)) > 0:
		out.append({"kind": "kills", "need": int(d["unlock_kills"])})
	return out

## Noch nicht erfuellte Bedingungen fuer das Upgrade von `b` auf `target_id`: [{"kind", "need", "have"}], leer = freigeschaltet.
## "wave": Anzahl gestarteter Wellen (in der Bauphase = geschaffte Wellen); "kills": Kills dieses Turms (bleiben beim Upgrade erhalten).
func unlock_unmet(b: Building, target_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in unlock_requirements(target_id):
		var have: int = wave_number() if r["kind"] == "wave" else ((b as Tower).kills if b is Tower else 0)
		if have < r["need"]:
			out.append({"kind": r["kind"], "need": r["need"], "have": have})
	return out

## Wie `unlock_unmet` fuer den Turm auf `cell` und die Pfadwahl `path` (leer ohne Turm/ohne naechste Stufe).
func upgrade_unmet(cell: Vector2i, path := "") -> Array[Dictionary]:
	var b := building_at(cell)
	if b == null or not b.alive:
		return []
	var nid := next_tier_id(b.def_id, path)
	return unlock_unmet(b, nid) if nid != "" else []

func preview_upgrade(player: int, cell: Vector2i, path := "") -> String:
	return _upgrade_check(player, cell, path)

## Spieler-Liste der Bereit-Abstimmung (z.B. Koop-Teilnehmer aus dem Start-Handshake). Ungueltige ids werden verworfen;
## ohne gueltige id bleibt es bei allen Slots.
func set_roster(ids: Array) -> void:
	var out: Array[int] = []
	for p in ids:
		if p is int and p >= 0 and p < golds.size() and not out.has(p):
			out.append(p)
	if out.is_empty():
		for p in golds.size():
			out.append(p)
	out.sort()
	roster = out
	ready_flags.fill(0)
	assign_areas()

## Koop-Bauzonen (PO-Wunsch): jeder Spieler des Rosters bekommt einen eigenen Bereich (`rules.map.areas.layout`). Die Zuordnung
## Bereich -> Spieler wird seed-deterministisch gemischt (eigener RNG-Strom, nicht Teil des Weltzustands: reine Funktion von
## Seed + Roster). Solo (ein Spieler): keine Zonen. Nur wenn rules.map.areas existiert.
func assign_areas() -> void:
	if map == null:
		return
	var cfg: Dictionary = rules.get("map", {}).get("areas", {})
	var owners: Array[int] = []
	if not cfg.is_empty() and roster.size() >= 2:
		owners.append_array(roster)
		var r := RngStreams.new(run_seed)
		for i in range(owners.size() - 1, 0, -1):
			var j := r.range_int("areas", i + 1)
			var t := owners[i]
			owners[i] = owners[j]
			owners[j] = t
	var layout := String(cfg.get("layout", "stripes"))
	map.assign_areas(layout, owners)
	if map.areas_active:   # jeder Spieler braucht genug bebaubare Kacheln, sonst anderes Layout, sonst keine Zonen
		for lay in [layout, "quadrants" if layout == "stripes" else "stripes"]:
			map.assign_areas(lay, owners)
			var ok := true
			for p in owners:
				ok = ok and map.area_cells(p) >= int(cfg["min_cells"])
			if ok:
				return
		map.assign_areas(layout, [])

## true, wenn der Spieler auf der Kachel bauen/verkaufen darf (Koop: nur im eigenen Bereich).
func area_ok(player: int, cell: Vector2i) -> bool:
	return map.area_allows(player, cell)

## "Bereit" setzen/zuruecknehmen (nur Bauphase, nur Spieler der Liste). Sind alle bereit, startet der
## WaveDirector die Welle noch in diesem Tick.
func try_ready(player: int, value: bool) -> bool:
	if director == null or not director.in_build_phase() or director.is_finished() or not roster.has(player):
		return false
	ready_flags[player] = 1 if value else 0
	events.append({"type": "ready", "player": player, "value": value})
	return true

func is_ready(player: int) -> bool:
	return player >= 0 and player < ready_flags.size() and ready_flags[player] == 1

func ready_count() -> int:
	var n := 0
	for p in roster:
		n += ready_flags[p]
	return n

func all_ready() -> bool:
	return not roster.is_empty() and ready_count() == roster.size()

func clear_ready() -> void:
	ready_flags.fill(0)

func building_at(cell: Vector2i) -> Building:
	return get_entity(_building_cells.get(cell, 0)) as Building

## Shop-Ids in Anzeigereihenfolge (Feld "order", dann id).
func shop_order() -> Array[String]:
	var ids: Array[String] = []
	for id in shop_defs:
		ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		var oa: int = shop_defs[a].get("order", 1000)
		var ob: int = shop_defs[b].get("order", 1000)
		return oa < ob if oa != ob else a < b)
	return ids

func shop_name(item_id: String) -> String:
	return shop_defs.get(item_id, {}).get("name", item_id)

## Verbleibende Ticks der Bauphase (0 in der Wellenphase).
func build_ticks_left() -> int:
	return maxi(0, director.timer) if director != null and director.in_build_phase() else 0

func spawn_enemy(type_index: int, hp: int) -> Enemy:
	var e := Enemy.new(type_index, rules["enemy_types"][type_index], hp, map.spawn)
	e.gold = kill_gold(e.gold, maxi(0, director.wave - 1))
	add_entity(e)
	e.start(self)
	return e

## Kill-Gold einer Einheit der Welle n (ab 0): Basis * (1000 + wachstum * n) / 1000 (Daten: rules.economy).
func kill_gold(base: int, n: int) -> int:
	var mult := mini(Fx.SAT, rules["economy"]["kill_gold_growth_permille"] * maxi(0, n))   # <= 1e5 * n: int64-sicher fuer n < 2^40
	if mult > 0 and base > Fx.SAT / mult * 1000:   # base * mult / 1000 wuerde SAT ueberschreiten (Ueberlaufschutz, #52)
		return Fx.SAT
	return mini(Fx.SAT, base + base * mult / 1000)

## Rundenbonus nach abgeschlossener Welle `wave` (1-basiert): an jeden Spieler des Rosters.
func round_bonus(wave: int) -> int:
	var ec: Dictionary = rules["economy"]
	return mini(Fx.SAT, ec["round_bonus_base"] + ec["round_bonus_per_wave"] * mini(maxi(0, wave - 1), 1 << 20))

func pay_round_bonus(wave: int) -> void:
	var b := round_bonus(wave)
	if b <= 0:
		return
	for p in roster:
		var f: Dictionary = _fac_by_id.get(factions[p], {})
		golds[p] = mini(Fx.SAT, golds[p] + Fx.mulpermille(Fx.mulpermille(b, int(f["round_bonus_permille"])) if not f.is_empty() else b, relic_permille("gold")))
	events.append({"type": "round_bonus", "wave": wave, "gold": b})

## Relikte (Roguelike-Teil, CORE_IDEA): nach jeder `rules.relics.every`-ten Welle bietet die Sim `choices` zufaellige,
## noch nicht gewaehlte Relikte an (Stream "relics"); ein Spieler des Rosters waehlt eines per RelicCommand. Wirkung
## teamweit und dauerhaft. Effekte: gold (Kill-/Rundengold), damage, range (je Promille-Zuschlag), lives (einmalig).
func relic_cfg() -> Dictionary:
	return rules.get("relics", {})

func relic_def(id: String) -> Dictionary:
	for r in relic_cfg().get("pool", []):
		if r["id"] == id:
			return r
	return {}

## Multiplikator (Promille, 1000 = neutral) aller gewaehlten Relikte des Effekts `effect` ("gold"|"damage"|"range").
func relic_permille(effect: String) -> int:
	var m := 1000
	for id in relics:
		var d := relic_def(id)
		if d.get("effect") == effect:
			m += int(d["value"])
	return m

## Wird nach jeder abgeschlossenen Welle gerufen (WaveDirector).
func offer_relics(wave: int) -> void:
	var cfg := relic_cfg()
	if cfg.is_empty() or not relic_offer.is_empty() or int(cfg["every"]) <= 0 or wave % int(cfg["every"]) != 0:
		return
	var cand: Array[String] = []
	for r in cfg["pool"]:
		if not relics.has(r["id"]):
			cand.append(r["id"])
	var out: Array[String] = []
	while out.size() < int(cfg["choices"]) and not cand.is_empty():
		out.append(cand.pop_at(rng.range_int("relics", cand.size())))
	relic_offer = out
	if not out.is_empty():
		events.append({"type": "relic_offer", "wave": wave, "offer": out.duplicate()})

## Relikt `index` des offenen Angebots waehlen. true bei Erfolg.
func try_pick_relic(player: int, index: int) -> bool:
	if not roster.has(player) or index < 0 or index >= relic_offer.size():
		return false
	var id := relic_offer[index]
	relics.append(id)
	relic_offer = []
	var d := relic_def(id)
	if d.get("effect") == "lives":
		lives = mini(Fx.SAT, lives + int(d["value"]))
	events.append({"type": "relic_picked", "player": player, "relic": id})
	return true

## Gold geht an den Besitzer des toetenden Turms (killer_owner), bei unbekanntem Besitzer an niemanden.
func on_enemy_killed(e: Enemy, killer_owner: int) -> void:
	if killer_owner >= 0 and killer_owner < golds.size():
		var f: Dictionary = _fac_by_id.get(factions[killer_owner], {})   # Fraktionsfaktor auf das Kill-Gold (Promille)
		golds[killer_owner] = mini(Fx.SAT, golds[killer_owner] + Fx.mulpermille(Fx.mulpermille(e.gold, int(f["kill_gold_permille"])) if not f.is_empty() else e.gold, relic_permille("gold")))
	kills += 1

func wave_number() -> int:
	return director.wave if director != null else 0

func get_entity(entity_id: int) -> SimEntity:
	return _by_id.get(entity_id)

func enemy_count() -> int:
	return enemies.size()

func add_entity(e: SimEntity) -> SimEntity:
	e.id = _next_id
	_next_id += 1
	_register(e)
	return e

## Trägt ein Entity (mit gesetzter id) in alle Indizes ein. Auch für Snapshot-Restore.
func _register(e: SimEntity) -> void:
	entities.append(e)
	_by_id[e.id] = e
	if e is Building:
		buildings.append(e)
	else:
		_actors.append(e)
		if e is Enemy:
			enemies.append(e)

func _clear_entities() -> void:
	entities.clear()
	enemies.clear()
	buildings.clear()
	_actors.clear()
	_by_id.clear()
	_dirty = false

## Ein Entity ist gestorben: im Tick-Ende aufräumen.
func note_death() -> void:
	_dirty = true

## Entfernt tote Entities aus allen Listen (stabil, ohne Neuallokation).
func _compact() -> void:
	for e in entities:
		if not e.alive:
			_by_id.erase(e.id)
	_compact_list(entities)
	_compact_list(enemies)
	_compact_list(buildings)
	_compact_list(_actors)
	_dirty = false

static func _compact_list(a: Array) -> void:
	var w := 0
	for i in a.size():
		var e = a[i]
		if e.alive:
			a[w] = e
			w += 1
	a.resize(w)

func is_lost() -> bool:
	return lives <= 0

## Sieg: alle Wellen gespielt, nichts mehr auf dem Feld.
func is_won() -> bool:
	return director != null and director.is_finished() and enemies.is_empty() and lives > 0

func is_over() -> bool:
	return is_lost() or is_won()

## Command für seinen Tick vormerken. Abgelehnt (false) werden: Commands in der Vergangenheit
## und Duplikate (gleicher Spieler/seq/Tick). Eine Obergrenze fuer Zukunfts-Ticks erzwingt die
## Netzschicht (LockstepSession), nicht die Sim (Tests/Bots planen Commands weit voraus).
## Lockstep (ADR-0014): Die Session darf nie einen verspaeteten Command liefern; sie stallt
## stattdessen und wertet ein false hier als schweren Fehler.
func submit(c: Command) -> bool:
	if c.tick < tick:
		return false
	if not _pending.has(c.tick):
		_pending[c.tick] = []
	for o in _pending[c.tick]:
		if o.player_id == c.player_id and o.seq == c.seq:
			return false
	_pending[c.tick].append(c)
	return true

static func _command_order(a: Command, b: Command) -> bool:
	if a.player_id != b.player_id:
		return a.player_id < b.player_id
	if a.seq != b.seq:
		return a.seq < b.seq
	return JSON.stringify(a.to_dict(), "", true) < JSON.stringify(b.to_dict(), "", true)

## Pause-Bauen (Solo, ADR-0021): fuehrt die fuer den aktuellen Tick vorgemerkten Commands sofort aus (gleiche
## Reihenfolge/Logik wie am Anfang von step()), ohne Akteure/Tuerme zu bewegen und ohne `tick` zu erhoehen.
## Das Ergebnis gleicht exakt einem Tick, in dem nur diese Commands lagen und danach "nichts" passiert; der
## naechste step() fuehrt keine davon nochmal aus. Tote Entities werden wie nach einem Tick entfernt.
func apply_commands_frozen() -> bool:
	if is_over():
		return true
	fired.clear()
	events.clear()
	_field_ops.clear()
	var cmds: Array = _pending.get(tick, [])
	cmds.sort_custom(SimWorld._command_order)
	for c in cmds:
		c.apply(self)
	_pending.erase(tick)
	if _dirty:
		_compact()
	return true

func step() -> void:
	if is_over():
		return
	fired.clear()
	events.clear()
	_field_ops.clear()
	var cmds: Array = _pending.get(tick, [])
	cmds.sort_custom(SimWorld._command_order)
	for c in cmds:
		c.apply(self)
	_pending.erase(tick)
	var i := 0
	while i < _actors.size():  # Index statt for-in: Spawns dieses Ticks werden noch im selben Tick bewegt
		var a := _actors[i]
		if a.alive:
			a.step(self)
			if not a.alive:
				_dirty = true
		i += 1
	if not enemies.is_empty():
		_build_grid()
	for b in buildings:
		if b.alive:
			b.step(self)
	if _dirty:
		_compact()
	tick += 1

## Gegner-Raster (Counting-Sort, reihenfolge-stabil) für Zielsuche/Flächenschaden.
func _build_grid() -> void:
	_grid_w = (map.width * Fx.ONE) / GRID_CELL + 1
	_grid_h = (map.height * Fx.ONE) / GRID_CELL + 1
	var cells := _grid_w * _grid_h
	_grid_start.resize(cells + 1)
	_grid_start.fill(0)
	var n := 0
	for e in enemies:
		if e.alive:
			_grid_start[_cell_of(e.x, e.y) + 1] += 1
			n += 1
	for c in cells:
		_grid_start[c + 1] += _grid_start[c]
	var fillp := _grid_start.duplicate()
	_grid_items.resize(n)
	for e in enemies:   # id aufsteigend => je Zelle id aufsteigend
		if e.alive:
			var c := _cell_of(e.x, e.y)
			_grid_items[fillp[c]] = e
			fillp[c] += 1

func _cell_of(x: int, y: int) -> int:
	return clampi(y / GRID_CELL, 0, _grid_h - 1) * _grid_w + clampi(x / GRID_CELL, 0, _grid_w - 1)

## Nächster lebender Gegner im Radius (Fixed-Point); bei Gleichstand gewinnt die kleinste id.
## Gültig in Phase 2 des Ticks (Raster steht).
func nearest_enemy(x: int, y: int, radius: int, air_ok := true) -> Enemy:
	var best: Enemy = null
	var best_d2 := radius * radius + 1
	var x0 := clampi((x - radius) / GRID_CELL, 0, _grid_w - 1)
	var x1 := clampi((x + radius) / GRID_CELL, 0, _grid_w - 1)
	var y0 := clampi((y - radius) / GRID_CELL, 0, _grid_h - 1)
	var y1 := clampi((y + radius) / GRID_CELL, 0, _grid_h - 1)
	for cy in range(y0, y1 + 1):
		var row := cy * _grid_w
		for k in range(_grid_start[row + x0], _grid_start[row + x1 + 1]):  # Zellen einer Zeile liegen zusammenhängend
			var e: Enemy = _grid_items[k]
			if not e.alive or (e.flying and not air_ok):
				continue
			var dx := e.x - x
			var dy := e.y - y
			var d2 := dx * dx + dy * dy
			if d2 < best_d2 or (d2 == best_d2 and best != null and e.id < best.id):
				best_d2 = d2
				best = e
	return best

## Alle lebenden Gegner im Kreis (inkl. Rand). Reihenfolge unspezifiziert (Aufrufer darf nur kommutativ wirken).
func enemies_in_radius(x: int, y: int, radius: int, air_ok := true) -> Array[Enemy]:
	var out: Array[Enemy] = []
	var r2 := radius * radius
	var x0 := clampi((x - radius) / GRID_CELL, 0, _grid_w - 1)
	var x1 := clampi((x + radius) / GRID_CELL, 0, _grid_w - 1)
	var y0 := clampi((y - radius) / GRID_CELL, 0, _grid_h - 1)
	var y1 := clampi((y + radius) / GRID_CELL, 0, _grid_h - 1)
	for cy in range(y0, y1 + 1):
		var row := cy * _grid_w
		for k in range(_grid_start[row + x0], _grid_start[row + x1 + 1]):
			var e: Enemy = _grid_items[k]
			if e.alive and (air_ok or not e.flying):
				var dx := e.x - x
				var dy := e.y - y
				if dx * dx + dy * dy <= r2:
					out.append(e)
	return out

func run(ticks: int) -> void:
	for i in ticks:
		step()

func state_hash() -> int:
	var h := StateHash.new()
	h.add_all([tick, kills, lives, _next_id, entities.size(), golds.size()])
	h.add_all(golds)
	h.add_all(roster)
	h.add_all(ready_flags)
	for r in relics:
		h.add_string(r)
	h.add(relics.size())
	for r in relic_offer:
		h.add_string(r)
	h.add(relic_offer.size())
	for p in golds.size():
		h.add_string(factions[p])
	for e in entities:
		h.add_all(e.state_ints())
	h.add(content_hash())
	h.add(map.fingerprint() if map != null else 0)
	h.add(map.areas_hash() if map != null else 0)
	var ticks: Array = _pending.keys()
	ticks.sort()
	for t in ticks:
		var cmds: Array = _pending[t].duplicate()
		cmds.sort_custom(SimWorld._command_order)
		for c in cmds:
			h.add_string(JSON.stringify(c.to_dict(), "", true))
	for e in entities:
		for s in e.identity_strings():
			h.add_string(s)
	var rs := rng.get_state()
	var names: Array = rs["state"].keys()
	names.sort()
	for n in names:
		h.add(rs["state"][n])
	return h.value()

## Hash ueber den Datenstand (rules + shop). Wird im Start-Handshake verglichen und fliesst in
## den State-Hash ein: unterschiedliche Builds/JSON werden sofort erkannt.
func content_hash() -> int:
	if _content_hash == 0:
		_content_hash = content_hash_of(rules, shop_defs)
		if _content_hash == 0:
			_content_hash = 1
	return _content_hash

static func content_hash_of(p_rules: Dictionary, p_shop: Dictionary) -> int:
	var h := StateHash.new()
	h.add_string(JSON.stringify(p_rules, "", true))
	h.add_string(JSON.stringify(p_shop, "", true))
	return h.value()

## Vollstaendiger Zustand (Resync, ADR-0014). Rules/Shop gehoeren nicht dazu (Handshake). Die Karte
## (Checkpoints) und die Flowfields werden aus Seed + Tuermen neu abgeleitet.
func to_dict() -> Dictionary:
	var ents := []
	for e in entities:
		ents.append(e.to_dict())
	var pend := {}
	for t in _pending:
		pend[t] = _pending[t].map(func(c): return c.to_dict())
	return {
		"seed": run_seed, "tick": tick, "golds": golds.duplicate(), "kills": kills, "lives": lives,
		"next_id": _next_id, "rng": rng.get_state(), "entities": ents, "pending": pend,
		"roster": roster.duplicate(), "ready": ready_flags.duplicate(),
		"relics": relics.duplicate(), "relic_offer": relic_offer.duplicate(),
		"factions": factions.map(func(f): return f),
	}

const _TOP_INTS := ["seed", "tick", "kills", "lives", "next_id"]
const _TOP_ARRAYS := ["golds", "entities", "factions"]
const _TOP_DICTS := ["rng", "pending"]
## Pflicht-Integerfelder je Entity-Art (zusaetzlich "id" int, "alive" bool).
const _ENTITY_INTS := {
	"wave_director": ["wave", "phase", "timer"],
	"enemy": ["ti", "cx", "cy", "nx", "ny", "leg", "sub", "hp", "max_hp", "rem", "slow_pm", "slow_left", "poison_dmg",
		"poison_left", "poison_owner", "gold"],
	"tower": ["cx", "cy", "owner", "cooldown", "cd_left", "paid", "damage", "range", "radius", "kills"],
}

const _SNAP_MAX_ENTRIES := 1 << 20   ## Obergrenze fuer Listen im Snapshot (Schutz vor Speicher-/Zeitbomben)

static func _in(v: Variant, lo: int, hi: int) -> bool:
	return v is int and v >= lo and v <= hi

## Prueft einen (nicht vertrauenswuerdigen) Snapshot auf Struktur, Wertebereiche und Verweise (Shop-
## Definitionen aus `p_shop`). Einzige Pruefstelle fuer Snapshots (#142).
## Gibt "" zurueck, wenn gueltig, sonst eine Fehlerbeschreibung. Alles, was die Karte braucht
## (Kachelindizes), prueft `_map_error` in from_dict.
static func snapshot_error(d: Dictionary, p_shop: Dictionary, p_rules: Dictionary = {}) -> String:
	for key in _TOP_INTS:
		if not d.get(key) is int:
			return "Feld %s fehlt/kein int" % key
	for key in _TOP_ARRAYS:
		if not d.get(key) is Array:
			return "Feld %s fehlt/kein Array" % key
	for key in _TOP_DICTS:
		if not d.get(key) is Dictionary:
			return "Feld %s fehlt/kein Dictionary" % key
	if not _in(d["kills"], 0, Fx.SAT):
		return "Feld kills ausserhalb [0, 2^40]"
	if not (_in(d["tick"], 0, Fx.SAT) and _in(d["lives"], -Fx.SAT, Fx.SAT) and _in(d["next_id"], 1, Fx.SAT)):
		return "Kopfwerte ausserhalb des Wertebereichs"
	if d["entities"].size() > _SNAP_MAX_ENTRIES or d["golds"].size() < 1 or d["golds"].size() > MAX_PLAYERS:
		return "Snapshot zu gross/leer"
	if not p_rules.is_empty() and d["golds"].size() != int(p_rules.get("players", -1)):
		return "golds: falsche Spielerzahl"
	for g in d["golds"]:
		if not _in(g, 0, Fx.SAT):
			return "golds: ausserhalb [0, 2^40]"
	var slots: int = d["golds"].size()
	if not d.has("roster"):   # Pflicht: ohne Roster ergaeben sich andere Bauzonen (#50)
		return "roster fehlt"
	if not (d["roster"] is Array and not d["roster"].is_empty() and d["roster"].size() <= slots):
		return "roster: ungueltig"
	var seen := {}
	for v in d["roster"]:
		if not _in(v, 0, slots - 1) or seen.has(v):
			return "roster: Spieler ausserhalb des Wertebereichs/doppelt"
		seen[v] = true
	for key in ["relics", "relic_offer"]:
		if d.has(key):
			var pool := {}
			for r in p_rules.get("relics", {}).get("pool", []):
				pool[r["id"]] = true
			if not (d[key] is Array and d[key].size() <= 64):
				return "%s: ungueltig" % key
			for v in d[key]:
				if not (v is String and (p_rules.is_empty() or pool.has(v))):
					return "%s: unbekanntes Relikt" % key
	if d.has("ready"):
		if not (d["ready"] is Array and d["ready"].size() == slots):
			return "ready: ungueltig"
		for v in d["ready"]:
			if not _in(v, 0, 1):
				return "ready: Wert ausserhalb des Wertebereichs"
	if d["factions"].size() != slots:
		return "factions: falsche Spielerzahl"
	for f in d["factions"]:
		if not (f is String and (f == "" or f in _SHOP_FACTIONS) and (f == "" or p_rules.is_empty() or not faction_in(p_rules, f).is_empty())):
			return "factions: unbekannte Fraktion"
	var rs: Dictionary = d["rng"]
	if not (rs.get("seed") is int and rs.get("state") is Dictionary):
		return "rng: ungueltig"
	if rs["state"].size() > 64 or not rs["seed"] is int:
		return "rng: zu viele Streams"
	for k in rs["state"]:
		if not (k is String and k.length() <= 64 and rs["state"][k] is int):
			return "rng: ungueltiger Streamzustand"
	for k in d["pending"]:
		if not (k is int and k >= d["tick"] and d["pending"][k] is Array and d["pending"][k].size() <= _SNAP_MAX_ENTRIES):
			return "pending: ungueltiger Eintrag"
		for cd in d["pending"][k]:
			if not cd is Dictionary:
				return "pending: Command kein Dictionary"
	var n_types: int = p_rules.get("enemy_types", []).size()
	var last_id := 0
	var directors := 0
	var need_wave := 0       ## hoechste Freischaltwelle der Tuerme
	var dir_wave := 0
	for ed in d["entities"]:
		if not (ed is Dictionary and ed.get("kind") is String and ed.get("id") is int and ed.get("alive") is bool):
			return "Entity ohne kind/id/alive"
		if ed["id"] <= last_id or ed["id"] >= d["next_id"]:
			return "Entity-ids nicht aufsteigend oder >= next_id"
		last_id = ed["id"]
		var kind: String = ed["kind"]
		if not _ENTITY_INTS.has(kind):
			return "Unbekannte Entity-Art '%s'" % kind.left(32)
		for f in _ENTITY_INTS[kind]:
			if not ed.get(f) is int:
				return "Entity %s: Feld %s fehlt/kein int" % [kind, f]
		if kind == "wave_director":
			directors += 1
			dir_wave = ed.get("wave", 0) if ed.get("wave") is int else 0
			if not (ed.get("queue") is Array and ed.get("hp") is Array):
				return "wave_director: queue/hp fehlen"
			if ed["queue"].size() > _SNAP_MAX_ENTRIES or ed["hp"].size() > _SNAP_MAX_ENTRIES:
				return "wave_director: Listen zu gross"
			if not (_in(ed["wave"], 0, Fx.SAT) and _in(ed["phase"], 0, 1) and _in(ed["timer"], -Fx.SAT, Fx.SAT)):
				return "wave_director: wave/phase/timer ausserhalb des Wertebereichs"
			for q in ed["queue"]:
				if not (q is Array and q.size() == 3 and _in(q[0], 0, Fx.SAT) and _in(q[1], 0, maxi(n_types - 1, 0))
						and _in(q[2], 0, Fx.SAT)):
					return "wave_director: ungueltiger Queue-Eintrag"
			for h in ed["hp"]:
				if not _in(h, 0, Fx.SAT):
					return "wave_director: ungueltige HP-Tabelle"
		elif kind == "enemy":
			for f in ["hp", "max_hp", "poison_dmg", "gold"]:
				if not _in(ed[f], 0, Fx.SAT):
					return "enemy: %s ausserhalb [0, 2^40]" % f
			if not (_in(ed["slow_pm"], 0, 999) and _in(ed["slow_left"], 0, 1 << 20) and _in(ed["poison_left"], 0, 1 << 20)
					and _in(ed["poison_owner"], -1, MAX_PLAYERS - 1)):
				return "enemy: Effekte ausserhalb des Wertebereichs"
			if not (_in(ed["ti"], 0, maxi(n_types - 1, 0)) and _in(ed["leg"], 0, 64) and _in(ed["sub"], 0, Fx.ONE - 1)
					and _in(ed["rem"], 0, TICKS_PER_SECOND - 1)):
				return "enemy: Fortschritt/Typ ausserhalb des Wertebereichs"
			for f in ["cx", "cy", "nx", "ny"]:
				if not _in(ed[f], 0, 1 << 16):
					return "enemy: Kachel ausserhalb des Wertebereichs"
			var etypes: Array = p_rules.get("enemy_types", [])
			if ed["ti"] < etypes.size() and etypes[ed["ti"]].get("flying", false):   # Flieger: Feldposition Pflicht (Obergrenze: _map_error)
				for f in ["x", "y"]:
					if not _in(ed.get(f), 0, (1 << 16) * Fx.ONE):
						return "Flieger: %s fehlt/ausserhalb des Wertebereichs" % f
		else:
			var def_id = ed.get("def")
			if not (def_id is String and p_shop.has(def_id) and p_shop[def_id].get("kind") == kind):
				return "Entity %s: unbekannte Definition" % kind
			if not (_in(ed["cooldown"], 0, Fx.SAT) and _in(ed["cd_left"], 0, Fx.SAT) and _in(ed["owner"], 0, MAX_PLAYERS - 1)
					and _in(ed["paid"], 0, Fx.SAT) and _in(ed["cx"], 0, 1 << 16) and _in(ed["cy"], 0, 1 << 16)):
				return "Entity %s: Wert ausserhalb des Wertebereichs" % kind
			for f in ["damage", "radius", "kills"]:
				if not _in(ed[f], 0, Fx.SAT):
					return "Entity %s: %s ausserhalb [0, 2^40]" % [kind, f]
			if not _in(ed["range"], 0, Building.RANGE_CAP):
				return "Entity %s: range ausserhalb [0, RANGE_CAP]" % kind
			var sdef: Dictionary = p_shop[def_id]   # Werte muessen der Shop-Definition entsprechen (#5)
			if ed["damage"] != sdef["damage"] or ed["range"] != sdef["range"] or ed["radius"] != sdef["radius"] \
					or ed["cooldown"] != sdef["cooldown"]:
				return "Entity %s: Werte weichen von der Shop-Definition ab" % kind
			if ed["kills"] < int(sdef.get("unlock_kills", 0)):   # Meisterstufe ohne die geforderten Kills ist nicht erreichbar (Exploit)
				return "Entity %s: kills unter der Freischaltbedingung der Stufe" % kind
			need_wave = maxi(need_wave, int(sdef.get("unlock_wave", 0)))
			if ed["paid"] != _paid_total(p_shop, sdef):   # bezahlter Wert = Summe der Preise der Stufen 1..n (sonst Verkaufs-Exploit)
				return "Entity %s: paid weicht vom Gesamtpreis der Stufen ab" % kind
	if directors != 1:
		return "Snapshot braucht genau einen wave_director"
	if dir_wave < need_wave:
		return "Turm auf einer Meisterstufe vor der Freischaltwelle"
	return ""

## Gesamtpreis einer Turmdefinition: Summe der Kosten der Stufen 1..tier desselben Typs (= `paid` eines Turms).
static func _paid_total(p_shop: Dictionary, sdef: Dictionary) -> int:
	var sum := 0
	for id in p_shop:
		var d: Dictionary = p_shop[id]
		if d["type"] == sdef["type"] and d["tier"] <= sdef["tier"] and d.get("path", "") in ["", sdef.get("path", "")]:
			sum += d["cost"]
	return mini(sum, Fx.SAT)

## Karten-abhaengige Pruefung (Kachelindizes, Nachbarschaft), nach `setup` der Karte.
static func _map_error(d: Dictionary, m: MapDef, p_rules: Dictionary) -> String:
	var cells := {}
	for ed in d["entities"]:
		match ed["kind"]:
			"enemy":
				var cur := Vector2i(ed["cx"], ed["cy"])
				var nxt := Vector2i(ed["nx"], ed["ny"])
				if not (m.in_bounds(cur) and m.in_bounds(nxt)) or absi(cur.x - nxt.x) + absi(cur.y - nxt.y) > 1:
					return "Gegner ausserhalb der Karte/Nachbarschaft"
				if ed["leg"] >= m.leg_count():
					return "Gegner mit ungueltiger Teilstrecke"
				if p_rules.get("enemy_types", [{}])[ed["ti"]].get("flying", false):   # Flieger: Position liegt im Feld, cur = Kachel darunter
					if not (ed["x"] >= 0 and ed["y"] >= 0 and ed["x"] < m.width * Fx.ONE and ed["y"] < m.height * Fx.ONE and ed["x"] / Fx.ONE == cur.x
							and ed["y"] / Fx.ONE == cur.y and cur == nxt):
						return "Flieger: Position passt nicht zur Kachel"
			"wave_director":
				pass
			_:
				var c := Vector2i(ed["cx"], ed["cy"])
				if not m.in_bounds(c):
					return "Gebaeude ausserhalb der Karte"
				if m.is_zone(c) and ed["alive"]:
					return "Gebaeude in einer Sperrzone"
				if m.is_rock(c) and ed["alive"]:
					return "Gebaeude auf einem Fels"
				if cells.has(c):
					return "zwei Gebaeude auf einer Kachel"
				cells[c] = true
	for t in d["pending"]:
		for cd in d["pending"][t]:
			if not (cd.get("k") is int and cd["k"] == t):
				return "pending: Command-Tick passt nicht zum Schluessel"
	return ""

## Baut eine Welt aus Snapshot + Regeln/Shop (gleicher Datenstand wie der Absender!).
## Gibt `null` zurueck (mit push_warning), wenn der Snapshot ungueltig ist - nie ein Skriptfehler.
static func from_dict(d: Dictionary, p_rules: Dictionary, p_shop: Dictionary) -> SimWorld:
	var err := snapshot_error(d, p_shop, p_rules)
	if err != "":
		push_warning("Snapshot abgelehnt: " + err)
		return null
	var w := SimWorld.new(d["seed"])
	if not w.setup(p_rules, p_shop):   # erzeugt Karte (Checkpoints deterministisch aus dem Seed)
		push_warning("Snapshot abgelehnt: ungueltige Daten")
		return null
	err = _map_error(d, w.map, p_rules)
	if err != "":
		push_warning("Snapshot abgelehnt: " + err)
		return null
	var pending: Dictionary = {}
	for t in d["pending"]:
		pending[t] = []
		for cd in d["pending"][t]:
			var c := Command.from_dict(cd)
			if c == null:
				push_warning("Snapshot abgelehnt: ungueltiger Command in pending")
				return null
			pending[t].append(c)
	w._clear_entities()
	w._building_cells.clear()
	w.tick = d["tick"]
	w.golds.clear()
	for g in d["golds"]:
		w.golds.append(g)
	w.kills = d["kills"]
	w.lives = d["lives"]
	w.set_roster(d["roster"])
	for p in w.golds.size():
		w.factions[p] = d["factions"][p]
	if d.has("ready"):
		w.ready_flags.clear()
		for v in d["ready"]:
			w.ready_flags.append(v)
	for r in d.get("relics", []):
		w.relics.append(r)
	for r in d.get("relic_offer", []):
		w.relic_offer.append(r)
	w._next_id = d["next_id"]
	w.rng.set_state(d["rng"])
	for ed in d["entities"]:
		var e: SimEntity
		match ed["kind"]:
			"wave_director":
				e = WaveDirector.new(p_rules["wave"], p_rules["enemy_types"])
				w.director = e
			"enemy":
				e = Enemy.new(ed["ti"], p_rules["enemy_types"][ed["ti"]], 0, w.map.spawn)
			"tower":
				e = Tower.new(p_shop[ed["def"]], Vector2i(ed["cx"], ed["cy"]), ed["owner"])
		e.load_dict(ed)
		w._register(e)
		if e is Building and e.alive:
			w._building_cells[e.cell] = e.id
			w.map.set_solid(e.cell, true)
	w.map.rebuild_fields()
	err = _path_error(w)
	if err != "":
		push_warning("Snapshot abgelehnt: " + err)
		return null
	w._pending = pending
	return w

## Nach dem Aufbau: Wegsperre-Invariante und Gegnerpositionen (#5). Ohne Weg bzw. mit einem Gegner auf einer Turmkachel
## oder in einem unerreichbaren Feld wuerde die Welle nie enden (Softlock).
static func _path_error(w: SimWorld) -> String:
	if not w.map.path_exists():
		return "Weg Spawn -> Checkpoints -> Ziel versperrt"
	for e in w.enemies:
		if not e.alive or e.flying:
			continue
		if w.map.is_solid(e.cur) or w.map.is_solid(e.nxt):
			return "Gegner auf einer Turmkachel"
		if w.map.field_at(e.leg, e.nxt) < 0:
			return "Gegner in einem unerreichbaren Feld"
	return ""
