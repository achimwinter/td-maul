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

var rng: RngStreams
var entities: Array[SimEntity] = []   ## alle Entities, id aufsteigend (Hash/Snapshot/Darstellung)
var enemies: Array[Enemy] = []        ## Teilmenge: Gegner, id aufsteigend
var buildings: Array[Building] = []   ## Teilmenge: Türme, id aufsteigend
var golds: Array[int] = []            ## Gold je Spieler (Index = player_id)
var roster: Array[int] = []           ## aktive Spieler-ids (Bereit-Abstimmung); Standard: alle Slots, im Koop die Teilnehmer
var ready_flags: Array[int] = []      ## je Slot 0/1: bereit zum Wellenstart (nur Bauphase), wird mit Wellenstart geleert
var hands: Array = []                 ## je Slot: Handkarten (Tuerm-ids, noch nicht platziert) dieser Bauphase (ADR-0018)
var drawn: Array = []                 ## je Slot: Entity-ids der aus der Hand platzierten, noch nicht entschiedenen Tuerme
var factions: Array[String] = []      ## je Slot: gewaehlte Fraktion ("" = neutral/Standardpool, sonst rules.factions[].id), Paket E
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
var _tier_index: Dictionary = {}      ## "typ|stufe" -> Shop-id (Kombinieren)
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
	hands.clear()
	drawn.clear()
	factions.clear()
	_fac_by_id.clear()
	for fd in rules.get("factions", []):
		_fac_by_id[fd["id"]] = fd
	_tier_index.clear()
	for id in shop_defs:
		_tier_index["%s|%d" % [shop_defs[id]["type"], shop_defs[id]["tier"]]] = id
	for p in int(rules["players"]):
		golds.append(rules["start_gold"])
		roster.append(p)
		ready_flags.append(0)
		hands.append([])
		drawn.append([])
		factions.append("")
	lives = rules["lives"]
	director = add_entity(WaveDirector.new(rules["wave"], rules["enemy_types"])) as WaveDirector
	assign_areas()   # Zonen sind eine Funktion von Seed + Roster; setup() und from_dict muessen identische Zonen ergeben (#50)
	deal_hands()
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
const _TYPE_INTS := {"hp_permille": [1, Fx.SAT], "speed": [1, 1 << 20], "gold": [0, Fx.SAT], "damage": [0, Fx.SAT],
	"armor_permille": [0, 999], "count": [1, 100000]}
const _SHOP_INTS := ["cost", "cooldown"]
const _SHOP_TARGETS := ["ground", "both"]
const _SHOP_DAMAGE_TYPES := ["physical", "magic"]
const _SHOP_CATEGORIES := ["single", "splash", "slow", "special"]
const _SHOP_FACTIONS := ["", "elves", "humans", "orcs", "undead"]   ## "" = neutral (Standardpool), sonst Fraktion (Paket E)
const _SHOP_MODES := ["single", "area", "slow", "poison", "stone"]
## Optionale Turm-Effektwerte mit Bereich (Verlangsamung, Gift).
const _SHOP_OPT_INTS := {"slow_permille": [0, 900], "slow_ticks": [0, 1 << 16], "poison_dmg": [0, Fx.SAT], "poison_ticks": [0, 1 << 16],
	# Fraktions-Spezialeffekte (Paket E): Ruestungsdurchschlag, Luftbonus, Hinrichtung, Kettenschaden, Kopfgeld
	"armor_pierce_permille": [0, 1000], "air_bonus_permille": [0, 100000], "execute_below_permille": [0, 1000],
	"execute_bonus_permille": [0, 100000], "chain": [0, 8], "chain_range": [0, 1000000], "chain_permille": [0, 1000],
	"kill_bonus": [0, Fx.SAT]}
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
				and sd["tier"] >= 1 and sd["tier"] <= 9 and sd.get("buyable") is bool):
			return "shop.%s: type/tier/buyable fehlen" % id
		if sd.has("targets") and not (sd["targets"] is String and sd["targets"] in _SHOP_TARGETS):
			return "shop.%s.targets ungueltig (ground|both)" % id
		for fk in [["damage_type", _SHOP_DAMAGE_TYPES], ["category", _SHOP_CATEGORIES], ["faction", _SHOP_FACTIONS]]:
			if sd.has(fk[0]) and not (sd[fk[0]] is String and sd[fk[0]] in fk[1]):
				return "shop.%s.%s ungueltig" % [id, fk[0]]
		for k in _SHOP_OPT_INTS:
			if sd.has(k) and not (sd[k] is int and sd[k] >= _SHOP_OPT_INTS[k][0] and sd[k] <= _SHOP_OPT_INTS[k][1]):
				return "shop.%s.%s ungueltig" % [id, k]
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
		var tk := "%s|%d" % [sd["type"], sd["tier"]]
		if kinds.has(tk):
			return "shop.%s: Typ/Stufe doppelt" % id
		kinds[tk] = true
	var ferr := _factions_error(p_rules, p_shop)
	if ferr != "":
		return ferr
	var dr = p_rules.get("draw")   # Zug-Mechanik: Anzahl, Pool (Stufe-1-Tuerme) und Steindefinition
	if not (dr is Dictionary and dr.get("count") is int and dr["count"] >= 1 and dr["count"] <= 16
			and dr.get("pool") is Array and dr["pool"].size() >= 1 and dr["pool"].size() <= 16 and dr.get("stone") is String):
		return "rules.draw ungueltig"
	for pid in dr["pool"]:
		if not (pid is String and p_shop.has(pid) and p_shop[pid]["tier"] == 1 and p_shop[pid]["mode"] != "stone"):
			return "rules.draw.pool: unbekannter oder ungueltiger Turm"
	if int(w.get("air_every", 0)) > 0:   # Flieger brauchen Luftabwehr: Pool muss einen Turm mit targets=both enthalten (#52)
		var has_aa := false
		for pid in dr["pool"]:
			has_aa = has_aa or p_shop[pid].get("targets", "ground") == "both"
		if not has_aa:
			return "rules.draw.pool: air_every > 0 braucht mindestens einen Turm mit targets=both"
	if not (p_shop.has(dr["stone"]) and p_shop[dr["stone"]]["mode"] == "stone" and p_shop[dr["stone"]]["buyable"]):
		return "rules.draw.stone: keine kaufbare Steindefinition"
	return ""

## Fraktionen (rules.factions, optional): eindeutige id, Gold-Faktoren, Pool aus Stufe-1-Tuerme der eigenen Fraktion.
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
					and p_shop[pid]["mode"] != "stone" and p_shop[pid].get("faction", "") == f["id"]):
				return "rules.factions.%s.pool: unbekannter Turm, nicht Stufe 1 oder falsche Fraktion" % f["id"]
			in_pool[pid] = true
	return ""

## Fraktions-Id -> Definition aus rules ("" = neutral/unbekannt: leeres Dictionary).
static func faction_in(p_rules: Dictionary, fid: String) -> Dictionary:
	for f in p_rules.get("factions", []):
		if f["id"] == fid:
			return f
	return {}

## Ziehpool einer Fraktion (Fallback und neutral: rules.draw.pool).
static func pool_in(p_rules: Dictionary, fid: String) -> Array:
	var f := faction_in(p_rules, fid)
	return f["pool"] if not f.is_empty() else p_rules["draw"]["pool"]

static func _is_cell(v: Variant, w: int, h: int) -> bool:
	return v is Array and v.size() == 2 and v[0] is int and v[1] is int and v[0] >= 0 and v[1] >= 0 and v[0] < w and v[1] < h

## Preis eines Turms (fest, aus den Daten).
func price_of(item_id: String) -> int:
	return shop_defs[item_id]["cost"]

func gold_of(player: int) -> int:
	return golds[player] if player >= 0 and player < golds.size() else 0

func can_build_at(cell: Vector2i) -> bool:
	return map.is_buildable(cell) and not _building_cells.has(cell)

## Turm bauen. Gibt "" bei Erfolg zurueck, sonst den Ablehnungsgrund ("invalid", "gold", "occupied", "enemy",
## "blocked", "rock" = natuerlicher Fels, "area" = fremder Bereich (Koop-Bauzonen), "phase" = nur in der Bauphase, "budget" = zu viele Wegberechnungen in diesem Tick, "nohand" = nur mit
## `from_command`: Turm liegt nicht in der Hand und ist nicht kaufbar); bei Ablehnung wird nichts veraendert und das Event "build_rejected" erzeugt.
## "blocked": nach dem Bau gaebe es keinen Weg Spawn -> Checkpoints -> Ziel mehr (oder ein Gegner waere eingeschlossen).
func try_build(player: int, item_id: String, cell: Vector2i, from_command := false) -> String:
	var from_hand := from_command and _hand_index(player, item_id) >= 0
	var reason := _build_check(player, item_id, cell, false, from_command, from_hand)
	if reason == "":
		var def: Dictionary = shop_defs[item_id]
		if from_hand:
			hands[player].remove_at(_hand_index(player, item_id))
			var hb := place_building(def, cell, player)   # Hindernis + Felder schon in _build_check
			hb.paid = 0   # geschenkt: keine Erstattung beim Verkauf
			drawn[player].append(hb.id)
		else:
			golds[player] -= def["cost"]
			place_building(def, cell, player)
		events.append({"type": "tower_built", "player": player, "cell": cell, "item": item_id})
		return ""
	events.append({"type": "build_rejected", "player": player, "cell": cell, "item": item_id, "reason": reason})
	return reason

## Wie try_build, aber rein lesend (keine Aenderung, kein Event): gibt "" zurueck, wenn der Bau jetzt gelingen wuerde,
## sonst den Ablehnungsgrund. Fuer Geisterbild/Vorschau der UI (`as_command`: wie ein Spieler-Command pruefen).
func preview_build(player: int, item_id: String, cell: Vector2i, as_command := false) -> String:
	return _build_check(player, item_id, cell, true, as_command, as_command and _hand_index(player, item_id) >= 0)

## Index der ersten Handkarte `item_id` des Spielers (-1 = keine).
func _hand_index(player: int, item_id: String) -> int:
	return hands[player].find(item_id) if player >= 0 and player < hands.size() else -1

func _build_check(player: int, item_id: String, cell: Vector2i, dry := false, from_command := false, from_hand := false) -> String:
	var def: Dictionary = shop_defs.get(item_id, {})
	if def.is_empty() or player < 0 or player >= golds.size() or not map.in_bounds(cell) or map.is_zone(cell):
		return "invalid"
	if not in_build_phase():
		return "phase"
	if from_command and not from_hand and not def.get("buyable", true):
		return "nohand"
	if map.is_rock(cell):
		return "rock"
	if not map.area_allows(player, cell):
		return "area"
	if _building_cells.has(cell) or map.is_solid(cell):
		return "occupied"
	if not from_hand and golds[player] < def["cost"]:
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
	drawn[player].erase(b.id)
	map.clear_solid(cell)
	events.append({"type": "tower_sold", "player": player, "cell": cell, "refund": Fx.mulpermille(b.paid, rules["sell_permille"])})
	return true

## Zug-Mechanik (ADR-0018): jeder Slot bekommt `rules.draw.count` zufaellige Stufe-1-Tuerme aus `rules.draw.pool`
## (eigener RNG-Stream je Spieler => unabhaengig von Verbrauch anderer Spieler/Streams). Aufruf bei Spielstart und
## bei jedem Beginn einer Bauphase.
func deal_hands() -> void:
	var dr: Dictionary = rules["draw"]
	for p in golds.size():
		var pool: Array = pool_of(p)
		var h := []
		for i in int(dr["count"]):
			h.append(pool[rng.range_int("draw_%d" % p, pool.size())])
		hands[p] = h
		drawn[p] = []

## Fraktion eines Slots ("" = neutral).
func faction_of(player: int) -> String:
	return factions[player] if player >= 0 and player < factions.size() else ""

## Ziehpool des Spielers (Stufe-1-Tuerme seiner Fraktion, sonst `rules.draw.pool`).
func pool_of(player: int) -> Array:
	var f: Dictionary = _fac_by_id.get(faction_of(player), {})
	return f["pool"] if not f.is_empty() else rules["draw"]["pool"]

## Fraktionswahl der Spieler `ids` setzen (`facs[i]` gehoert zu `ids[i]`), nur vor dem ersten Tick, alles oder nichts.
## Unbekannte Fraktionen (nicht "" und nicht in rules.factions) lehnen die ganze Wahl ab (false). Danach werden alle
## Haende aus dem Pool der Fraktion neu gezogen; der Startgold-Bonus der Fraktion wird gutgeschrieben.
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
	deal_hands()
	return true

## Gold gutschreiben (Kopfgeld u.a.), gedeckelt.
func grant_gold(player: int, amount: int) -> void:
	if player >= 0 and player < golds.size():
		golds[player] = mini(Fx.SAT, golds[player] + amount)

## Behalte den Turm auf `cell` (muss aus der aktuellen Ziehung stammen), alle anderen Tuerme dieser Ziehung werden zu
## Steinen, uebrige Handkarten verfallen. Nur in der Bauphase.
func try_keep(player: int, cell: Vector2i) -> bool:
	var b := building_at(cell)
	var reason := ""
	if not in_build_phase():
		reason = "phase"
	elif player < 0 or player >= golds.size() or b == null or not b.alive or b.owner_id != player or not drawn[player].has(b.id):
		reason = "invalid"
	if reason != "":
		events.append({"type": "keep_rejected", "player": player, "cell": cell, "reason": reason})
		return false
	_resolve_draw(player, b.id)
	events.append({"type": "tower_kept", "player": player, "cell": cell})
	return true

## Ziehung abschliessen: `keep_id` bleibt (0 = keiner), die uebrigen platzierten Tuerme werden zu Steinen.
func _resolve_draw(player: int, keep_id: int) -> void:
	for id in drawn[player]:
		if id != keep_id:
			var t := get_entity(id) as Building
			if t != null and t.alive:
				_to_stone(t)
	drawn[player] = []
	hands[player] = []

## Ersetzt einen Turm durch einen Stein derselben Kachel (Hindernis bleibt, Felder aendern sich nicht).
func _to_stone(b: Building) -> void:
	var stone := Tower.new(shop_defs[rules["draw"]["stone"]], b.cell, b.owner_id)
	stone.paid = 0   # Hand-Steine sind geschenkt (sonst Gold-Farm): nur gekaufte Steine erstatten
	b.alive = false
	note_death()
	add_entity(stone)
	_building_cells[b.cell] = stone.id
	events.append({"type": "tower_stoned", "player": b.owner_id, "cell": b.cell})

## Beim Wellenstart: offene Ziehungen automatisch entscheiden (erster platzierter Turm bleibt), Hand verfaellt.
func resolve_pending_draws() -> void:
	for p in golds.size():
		var keep_id := 0
		for id in drawn[p]:
			var t := get_entity(id) as Building
			if t != null and t.alive:
				keep_id = id
				break
		_resolve_draw(p, keep_id)

## Stufe+1-Definition zu einer Shop-id ("" = hoechste Stufe/keine).
func next_tier_id(def_id: String) -> String:
	var d: Dictionary = shop_defs.get(def_id, {})
	return _tier_index.get("%s|%d" % [d.get("type", ""), int(d.get("tier", 0)) + 1], "") if not d.is_empty() else ""

## Zwei eigene, entschiedene Tuerme gleicher Definition zu Stufe+1 verschmelzen: neuer Turm auf `a`, Kachel `b` wird frei
## (Felder werden neu berechnet). Bezahlter Wert = Summe. Nur Bauphase. Gibt "" oder den Ablehnungsgrund zurueck.
func try_combine(player: int, a: Vector2i, b: Vector2i, from_command := false) -> String:
	var reason := _combine_check(player, a, b)
	if reason == "" and from_command and not _spend_field_op(player):
		reason = "budget"
	if reason != "":
		events.append({"type": "combine_rejected", "player": player, "cell": a, "other": b, "reason": reason})
		return reason
	var ba := building_at(a)
	var bb := building_at(b)
	var next_id := next_tier_id(ba.def_id)
	var paid := mini(Fx.SAT, ba.paid + bb.paid)
	ba.alive = false
	bb.alive = false
	note_death()
	_building_cells.erase(b)
	var nt := place_building(shop_defs[next_id], a, player)
	nt.paid = paid
	map.clear_solid(b)
	events.append({"type": "tower_combined", "player": player, "cell": a, "other": b, "item": next_id})
	return ""

## Rein lesende Pruefung (auch fuer die UI): "" = Kombinieren moeglich.
func _combine_check(player: int, a: Vector2i, b: Vector2i) -> String:
	if not in_build_phase():
		return "phase"
	if not map.area_allows(player, a) or not map.area_allows(player, b):
		return "area"
	var ba := building_at(a)
	var bb := building_at(b)
	if player < 0 or player >= golds.size() or a == b or ba == null or bb == null or not ba.alive or not bb.alive \
			or ba.owner_id != player or bb.owner_id != player:
		return "invalid"
	if drawn[player].has(ba.id) or drawn[player].has(bb.id):
		return "pending"
	if ba.def_id != bb.def_id:
		return "mismatch"
	if next_tier_id(ba.def_id) == "":
		return "max"
	return ""

func preview_combine(player: int, a: Vector2i, b: Vector2i) -> String:
	return _combine_check(player, a, b)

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

## Kaufbare Shop-Ids (Steine) in Anzeigereihenfolge.
func buyable_order() -> Array[String]:
	var ids: Array[String] = []
	for id in shop_order():
		if shop_defs[id].get("buyable", true):
			ids.append(id)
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
		golds[p] = mini(Fx.SAT, golds[p] + (Fx.mulpermille(b, int(f["round_bonus_permille"])) if not f.is_empty() else b))
	events.append({"type": "round_bonus", "wave": wave, "gold": b})

## Gold geht an den Besitzer des toetenden Turms (killer_owner), bei unbekanntem Besitzer an niemanden.
func on_enemy_killed(e: Enemy, killer_owner: int) -> void:
	if killer_owner >= 0 and killer_owner < golds.size():
		var f: Dictionary = _fac_by_id.get(factions[killer_owner], {})   # Fraktionsfaktor auf das Kill-Gold (Promille)
		golds[killer_owner] = mini(Fx.SAT, golds[killer_owner] + (Fx.mulpermille(e.gold, int(f["kill_gold_permille"])) if not f.is_empty() else e.gold))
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
	for p in golds.size():
		h.add_all([hands[p].size(), drawn[p].size()])
		h.add_string(factions[p])
		for it in hands[p]:
			h.add_string(it)
		h.add_all(drawn[p])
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
		"factions": factions.map(func(f): return f), "hands": hands.map(func(h): return h.duplicate()), "drawn": drawn.map(func(d): return d.duplicate()),
	}

const _TOP_INTS := ["seed", "tick", "kills", "lives", "next_id"]
const _TOP_ARRAYS := ["golds", "entities", "hands", "drawn", "factions"]
const _TOP_DICTS := ["rng", "pending"]
## Pflicht-Integerfelder je Entity-Art (zusaetzlich "id" int, "alive" bool).
const _ENTITY_INTS := {
	"wave_director": ["wave", "phase", "timer"],
	"enemy": ["ti", "cx", "cy", "nx", "ny", "leg", "sub", "hp", "max_hp", "rem", "slow_pm", "slow_left", "poison_dmg",
		"poison_left", "poison_owner", "gold"],
	"tower": ["cx", "cy", "owner", "cooldown", "cd_left", "paid", "damage", "range", "radius"],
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
	if d.has("ready"):
		if not (d["ready"] is Array and d["ready"].size() == slots):
			return "ready: ungueltig"
		for v in d["ready"]:
			if not _in(v, 0, 1):
				return "ready: Wert ausserhalb des Wertebereichs"
	if d["hands"].size() != slots or d["drawn"].size() != slots:
		return "hands/drawn: falsche Spielerzahl"
	if d["factions"].size() != slots:
		return "factions: falsche Spielerzahl"
	for f in d["factions"]:
		if not (f is String and (f == "" or f in _SHOP_FACTIONS) and (f == "" or p_rules.is_empty() or not faction_in(p_rules, f).is_empty())):
			return "factions: unbekannte Fraktion"
	var max_hand: int = int(p_rules.get("draw", {}).get("count", 16))
	for p in slots:
		if not (d["hands"][p] is Array and d["hands"][p].size() <= max_hand and d["drawn"][p] is Array and d["drawn"][p].size() <= max_hand):
			return "hands/drawn: ungueltig"
		var pool: Array = pool_in(p_rules, d["factions"][p]) if not p_rules.is_empty() else []
		for it in d["hands"][p]:
			if not (it is String and p_shop.has(it) and (pool.is_empty() or pool.has(it))):
				return "hands: unbekannte Karte"
		for did in d["drawn"][p]:
			if not _in(did, 1, Fx.SAT):
				return "drawn: ungueltige id"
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
			for f in ["damage", "radius"]:
				if not _in(ed[f], 0, Fx.SAT):
					return "Entity %s: %s ausserhalb [0, 2^40]" % [kind, f]
			if not _in(ed["range"], 0, Building.RANGE_CAP):
				return "Entity %s: range ausserhalb [0, RANGE_CAP]" % kind
			var sdef: Dictionary = p_shop[def_id]   # Werte muessen der Shop-Definition entsprechen (#5)
			if ed["damage"] != sdef["damage"] or ed["range"] != sdef["range"] or ed["radius"] != sdef["radius"] \
					or ed["cooldown"] != sdef["cooldown"]:   # `paid` ist Spielzustand (geschenkte Tuerme: 0, Kombinationen: Summe)
				return "Entity %s: Werte weichen von der Shop-Definition ab" % kind
	if directors != 1:
		return "Snapshot braucht genau einen wave_director"
	return ""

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
		w.hands[p] = d["hands"][p].duplicate()
		w.drawn[p] = d["drawn"][p].duplicate()
	if d.has("ready"):
		w.ready_flags.clear()
		for v in d["ready"]:
			w.ready_flags.append(v)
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
	if err == "":
		err = _draw_error(w)
	if err != "":
		push_warning("Snapshot abgelehnt: " + err)
		return null
	w._pending = pending
	return w

## `drawn` darf nur lebende Tuerme des jeweiligen Spielers nennen (sonst koennte "Behalten" ins Leere laufen).
static func _draw_error(w: SimWorld) -> String:
	for p in w.drawn.size():
		for id in w.drawn[p]:
			var b := w.get_entity(id) as Building
			if b == null or not b.alive or b.owner_id != p:
				return "drawn: Verweis auf unbekannten Turm"
	return ""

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
