class_name RogueSimWorld
extends SimBase
## Deterministische Simulation (ADR-0004/0005/0008). Kennt keine Nodes.
## Ablauf pro Tick: Commands dieses Ticks (sortiert) -> Phase 1: alle Nicht-Gebäude (Director, Gegner)
## in id-Reihenfolge -> Gegner-Raster bauen -> Phase 2: Gebäude in id-Reihenfolge (zielen auf das
## Raster, d.h. auf die Positionen NACH der Bewegung) -> Aufräumen (nur wenn etwas gestorben ist) -> tick++.

## Obergrenze fuer Level-up-Schadensbonus (Promille, #144): unter der harten `mulpermille`-Grenze 2^23
## (1000 + Bonus < 2^23), mit Sicherheitsabstand wie Fx.PERMILLE_MAX.
const DMG_BONUS_MAX := Fx.PERMILLE_MAX - 1000
## TICKS_PER_SECOND (20; 1 Kachel/s = exakt 50/1000 Kachel pro Tick) erbt die Welt von SimBase.

var rng: RngStreams
var entities: Array[RogueSimEntity] = []   ## alle Entities, id aufsteigend (Hash/Snapshot/Darstellung)
var enemies: Array[RogueEnemy] = []        ## Teilmenge: Gegner, id aufsteigend
var buildings: Array[RogueBuilding] = []   ## Teilmenge: Türme/Hilfsgebäude, id aufsteigend
var gold: int = 0
var exp: int = 0
var kills: int = 0
var base_hp: int = 25
var rules: Dictionary = {}
var map: RogueMapDef
var director: RogueWaveDirector
var shop_defs: Dictionary = {}     ## id -> Definition (data/shop)
var buy_counts: Dictionary = {}    ## id -> bisherige Käufe (Preis steigt exponentiell)
var dmg_bonus: Dictionary = {}     ## Turmmodus -> Bonus in Promille (Level-up)
var level := 1
var exp_needed := 0
var exp_per_sec := 0
var gold_per_sec := 0
var pending_choices: Array = []    ## Warteschlange offener Level-up-Wahlen; je Eintrag 3 Options-ids
var _levelup_by_id: Dictionary = {}   ## Option-id -> Definition (rules.levelup.options)
var _levelup_ids: Array[String] = []  ## Options-ids in Datenreihenfolge
## (`tick`, `run_seed`, `fired`, `events` kommen aus SimBase; events = enemy_died|enemy_reached_base|utility_produced ...)

var _next_id: int = 1
var _pending: Dictionary = {}  # tick -> Array[Command]
var _building_cells: Dictionary = {}  # Vector2i -> id
var _prices: Dictionary = {}
var _actors: Array[RogueSimEntity] = []    ## Nicht-Gebäude (Director, Gegner, ...), id aufsteigend
var _by_id: Dictionary = {}           ## id -> Entity
var _dirty := false                   ## mindestens ein Entity ist gestorben => aufräumen
const GRID_CELL := 4 * Fx.ONE         ## Kantenlänge einer Rasterzelle (4 Kacheln)
var _grid_w := 0
var _grid_h := 0
var _grid_start := PackedInt32Array() ## Counting-Sort-Offsets je Zelle (Länge Zellen + 1)
var _grid_items: Array[RogueEnemy] = []    ## lebende Gegner, nach Zelle sortiert
var _content_hash := 0
var data_err := ""                  ## Grund, falls setup() die Daten abgelehnt hat
var _upgrade_prices: Dictionary = {}   ## def_id -> Array: Preis je Upgrade-Stufe (reiner Cache, abgeleitet)

func _init(p_seed: int) -> void:
	run_seed = p_seed
	rng = RngStreams.new(p_seed)

## Spiel aus Regeldaten aufbauen (data/rules.json): Karte generieren, Startwerte, Wellen.
## Gibt false zurueck (Welt unbrauchbar, `data_err` gesetzt), wenn die Daten ungueltig sind.
func setup(p_rules: Dictionary, p_shop: Dictionary = {}) -> bool:
	data_err = data_error(p_rules, p_shop)
	if data_err != "":
		push_error("Ungueltige Spieldaten: " + data_err)
		return false
	rules = p_rules
	_content_hash = 0
	shop_defs = p_shop
	_levelup_ids.clear()
	_levelup_by_id.clear()
	for o in rules["levelup"]["options"]:
		_levelup_ids.append(o["id"])
		_levelup_by_id[o["id"]] = o
	var m: Dictionary = rules["map"]
	map = RogueMapDef.generate(rng, m["width"], m["height"], m["roads"], m["margin"])
	if map.is_fallback:
		push_warning("RogueSimWorld: Fallback-Karte (Kreuz) statt Zufallskarte, Seed %d" % run_seed)
	gold = rules["start_gold"]
	exp_needed = rules["levels"]["exp_base"]
	base_hp = rules["base_hp"]
	director = add_entity(RogueWaveDirector.new(rules["wave"])) as RogueWaveDirector
	return true

## Prueft Daten auf Ueberlauf-Obergrenzen (Fixed-Point-Sicherheit, ADR-0008): Promille-Faktoren < Fx.PERMILLE_MAX,
## Betraege/Werte <= Fx.SAT (2^40), Reichweiten <= RogueBuilding.RANGE_CAP. Gibt "" zurueck, wenn alles passt,
## sonst die erste Verletzung. Untergrenzen/Semantik pruefen die Datentests.
static func data_error(p_rules: Dictionary, p_shop: Dictionary) -> String:
	var shape := _shape_error(p_rules, p_shop)
	if shape != "":
		return shape
	var checks: Array = []   # [Pfad, Wert, ist_promille, Grenze]
	for sec in ["wave", "upgrades", "levels", "enemy"]:
		var d: Dictionary = p_rules.get(sec, {})
		for k in d:
			if d[k] is int:
				checks.append(["%s.%s" % [sec, k], d[k], str(k).ends_with("_permille")])
	for k in ["start_gold", "base_hp"]:
		if p_rules.get(k) is int:
			checks.append([k, p_rules[k], false])
	for o in p_rules.get("levelup", {}).get("options", []):
		if o is Dictionary and o.get("amount") is int:
			checks.append(["levelup.%s.amount" % o.get("id", "?"), o["amount"], o.get("effect") == "damage"])
	for id in p_shop:
		var sd: Dictionary = p_shop[id]
		for k in sd:
			if sd[k] is int:
				var cap := RogueBuilding.RANGE_CAP if k in ["range", "radius"] else Fx.SAT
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
	"map": {"width": [8, 1000], "height": [8, 1000], "roads": [1, 16], "margin": [0, 100]},
	"wave": {"first_tick": [0, Fx.SAT], "interval_ticks": [0, Fx.SAT], "spawn_gap_ticks": [0, 1 << 20],
		"enemies_base": [0, 100000], "extra_every_waves": [0, Fx.SAT], "hp0": [0, Fx.SAT], "hp_growth_permille": [0, Fx.SAT]},
	"enemy": {"gold": [0, Fx.SAT], "exp": [0, Fx.SAT], "damage": [0, Fx.SAT], "speed": [0, 1 << 20]},
	"upgrades": {"power_permille": [0, Fx.SAT], "cooldown_permille": [0, Fx.SAT], "range_permille": [0, Fx.SAT],
		"min_cooldown": [0, Fx.SAT]},
	"levels": {"exp_base": [0, Fx.SAT], "exp_growth_permille": [0, Fx.SAT]},
}
const _SHOP_INTS := ["cost", "cost_growth_permille", "cooldown", "upgrade_cost", "upgrade_growth_permille"]

static func _shape_error(p_rules: Dictionary, p_shop: Dictionary) -> String:
	for sec in _RULE_INTS:
		if not p_rules.get(sec) is Dictionary:
			return "rules.%s fehlt" % sec
		for k in _RULE_INTS[sec]:
			var v = p_rules[sec].get(k)
			if not v is int:
				return "rules.%s.%s fehlt/kein int" % [sec, k]
			if v < _RULE_INTS[sec][k][0] or v > _RULE_INTS[sec][k][1]:
				return "rules.%s.%s ausserhalb [%d, %d]" % [sec, k, _RULE_INTS[sec][k][0], _RULE_INTS[sec][k][1]]
	for k in ["start_gold", "base_hp"]:
		if not p_rules.get(k) is int:
			return "rules.%s fehlt/kein int" % k
	var opts = p_rules.get("levelup", {}).get("options") if p_rules.get("levelup") is Dictionary else null
	if not (opts is Array and opts.size() >= 3):
		return "rules.levelup.options braucht mindestens 3 Optionen"
	var seen := {}
	for o in opts:
		if not (o is Dictionary and o.get("id") is String and o.get("effect") is String and o.get("amount") is int
				and (o.get("effect") != "damage" or o.get("mode") is String)):
			return "rules.levelup.options: ungueltige Option"
		if seen.has(o["id"]) or not (o["effect"] in ["exp_per_sec", "gold_per_sec", "damage"]):
			return "rules.levelup.options: doppelte id oder unbekannter Effekt"
		seen[o["id"]] = true
	for id in p_shop:
		var sd = p_shop[id]
		if not (id is String and sd is Dictionary and sd.get("id") == id and sd.get("kind") in ["tower", "utility"]):
			return "shop.%s: id/kind ungueltig" % str(id).left(32)
		for k in _SHOP_INTS:
			if not sd.get(k) is int:
				return "shop.%s.%s fehlt/kein int" % [id, k]
		if sd["kind"] == "tower":
			if not (sd.get("mode") is String and sd.get("damage") is int and sd.get("range") is int and sd.get("radius") is int):
				return "shop.%s: Turmfelder fehlen" % id
		elif not (sd.get("produces") is String and sd.get("amount") is int):
			return "shop.%s: Utility-Felder fehlen" % id
	return ""

## Aktueller Preis eines Shop-Gegenstands (exponentiell je Kauf, ganzzahlig).
## Rein lesend (kein Cache-Schreiben).
func price_of(item_id: String) -> int:
	return _prices.get(item_id, shop_defs[item_id]["cost"])

## Preis-/Schwellenwachstum: mindestens +1, saturiert bei Fx.SAT.
static func _grow(v: int, permille: int) -> int:
	return mini(Fx.SAT, maxi(v + 1, Fx.mulpermille(v, permille)))

func record_purchase(item_id: String) -> void:
	var p := price_of(item_id)
	_prices[item_id] = _grow(p, int(shop_defs[item_id]["cost_growth_permille"]))
	buy_counts[item_id] = buy_counts.get(item_id, 0) + 1

func can_build_at(cell: Vector2i) -> bool:
	return map.is_buildable(cell) and not _building_cells.has(cell)

func place_building(def: Dictionary, cell: Vector2i, owner_id: int) -> RogueBuilding:
	var b: RogueBuilding
	if def["kind"] == "tower":
		b = RogueTower.new(def, cell, owner_id)
	else:
		b = RogueUtility.new(def, cell, owner_id)
	add_entity(b)
	_building_cells[cell] = b.id
	return b

func building_at(cell: Vector2i) -> RogueBuilding:
	return get_entity(_building_cells.get(cell, 0)) as RogueBuilding

func damage_permille(mode: String) -> int:
	return 1000 + mini(DMG_BONUS_MAX, dmg_bonus.get(mode, 0))

func upgrade_price(b: RogueBuilding) -> int:
	var table: Array = _upgrade_prices.get(b.def_id, [])
	if table.is_empty():
		table = [int(shop_defs[b.def_id]["upgrade_cost"])]
		_upgrade_prices[b.def_id] = table
	var growth := int(shop_defs[b.def_id]["upgrade_growth_permille"])
	while table.size() <= b.level:   # inkrementell erweitern: O(1) amortisiert statt O(level) pro Aufruf
		table.append(_grow(table[-1], growth))
	return table[b.level]

## Level-up-Wahl anwenden (Option aus der ältesten offenen Wahl).
func choose_levelup(index: int) -> bool:
	if pending_choices.is_empty() or index < 0 or index >= 3:
		return false
	var opt: String = pending_choices.pop_front()[index]
	var o: Dictionary = _levelup_by_id[opt]
	match o["effect"]:
		"exp_per_sec": exp_per_sec = mini(Fx.SAT, exp_per_sec + o["amount"])
		"gold_per_sec": gold_per_sec = mini(Fx.SAT, gold_per_sec + o["amount"])
		# saturiert bei DMG_BONUS_MAX: 1000 + Bonus bleibt unter der mulpermille-Grenze 2^23 (#144)
		"damage": dmg_bonus[o["mode"]] = mini(DMG_BONUS_MAX, dmg_bonus.get(o["mode"], 0) + o["amount"])
		_: push_error("Unbekannter Level-up-Effekt: %s" % o["effect"])
	return true

## Definition einer Level-up-Option (Daten aus rules.json): id, effect, amount, divisor, text, ggf. mode.
func levelup_option(opt_id: String) -> Dictionary:
	return _levelup_by_id.get(opt_id, {})

## Anzeigewert einer Option (amount / divisor), z.B. 250 Promille -> 25 (%).
func levelup_value(opt_id: String) -> int:
	var o := levelup_option(opt_id)
	return int(o.get("amount", 0)) / maxi(1, int(o.get("divisor", 1)))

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

## Tick, in dem die nächste Welle startet (0 = Director fehlt).
func next_wave_tick() -> int:
	return director.next_wave_tick() if director != null else 0

func _check_level_up() -> void:
	while exp_needed > 0 and exp >= exp_needed:
		exp -= exp_needed
		level += 1
		exp_needed = _grow(exp_needed, int(rules["levels"]["exp_growth_permille"]))
		# 3 verschiedene Optionen (Fisher-Yates mit Stream "levelup")
		var pool := _levelup_ids.duplicate()
		for i in range(pool.size() - 1, 0, -1):
			var j := rng.range_int("levelup", i + 1)
			var t = pool[i]
			pool[i] = pool[j]
			pool[j] = t
		pending_choices.append(pool.slice(0, 3))

func spawn_enemy(road_index: int, hp: int) -> RogueEnemy:
	var e: Dictionary = rules["enemy"]
	return add_entity(RogueEnemy.new(map.roads[road_index], hp, e["speed"], e["damage"], road_index)) as RogueEnemy

func on_enemy_killed(_e: RogueEnemy) -> void:
	gold += rules["enemy"]["gold"]
	exp += rules["enemy"]["exp"]
	kills += 1

func wave_number() -> int:
	return director.wave if director != null else 0

func get_entity(entity_id: int) -> RogueSimEntity:
	return _by_id.get(entity_id)

func enemy_count() -> int:
	return enemies.size()

func is_lost() -> bool:
	return base_hp <= 0

func add_entity(e: RogueSimEntity) -> RogueSimEntity:
	e.id = _next_id
	_next_id += 1
	_register(e)
	return e

## Trägt ein Entity (mit gesetzter id) in alle Indizes ein. Auch für Snapshot-Restore.
func _register(e: RogueSimEntity) -> void:
	entities.append(e)
	_by_id[e.id] = e
	if e is RogueBuilding:
		buildings.append(e)
	else:
		_actors.append(e)
		if e is RogueEnemy:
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

func step() -> void:
	if is_lost():
		return
	fired.clear()
	events.clear()
	if tick == 0 and map != null and map.is_fallback:
		events.append({"type": "map_fallback"})   # Kreuz-Karte statt Zufallskarte (nicht still, #113)
	var cmds: Array = _pending.get(tick, [])
	cmds.sort_custom(RogueSimWorld._command_order)
	for c in cmds:
		c.apply(self)
	_pending.erase(tick)
	if tick > 0 and tick % TICKS_PER_SECOND == 0:
		gold += gold_per_sec
		exp += exp_per_sec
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
	_check_level_up()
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
func nearest_enemy(x: int, y: int, radius: int) -> RogueEnemy:
	var best: RogueEnemy = null
	var best_d2 := radius * radius + 1
	var x0 := clampi((x - radius) / GRID_CELL, 0, _grid_w - 1)
	var x1 := clampi((x + radius) / GRID_CELL, 0, _grid_w - 1)
	var y0 := clampi((y - radius) / GRID_CELL, 0, _grid_h - 1)
	var y1 := clampi((y + radius) / GRID_CELL, 0, _grid_h - 1)
	for cy in range(y0, y1 + 1):
		var row := cy * _grid_w
		for k in range(_grid_start[row + x0], _grid_start[row + x1 + 1]):  # Zellen einer Zeile liegen zusammenhängend
			var e: RogueEnemy = _grid_items[k]
			if not e.alive:
				continue
			var dx := e.x - x
			var dy := e.y - y
			var d2 := dx * dx + dy * dy
			if d2 < best_d2 or (d2 == best_d2 and best != null and e.id < best.id):
				best_d2 = d2
				best = e
	return best

## Alle lebenden Gegner im Kreis (inkl. Rand). Reihenfolge unspezifiziert (Aufrufer darf nur kommutativ wirken).
func enemies_in_radius(x: int, y: int, radius: int) -> Array[RogueEnemy]:
	var out: Array[RogueEnemy] = []
	var r2 := radius * radius
	var x0 := clampi((x - radius) / GRID_CELL, 0, _grid_w - 1)
	var x1 := clampi((x + radius) / GRID_CELL, 0, _grid_w - 1)
	var y0 := clampi((y - radius) / GRID_CELL, 0, _grid_h - 1)
	var y1 := clampi((y + radius) / GRID_CELL, 0, _grid_h - 1)
	for cy in range(y0, y1 + 1):
		var row := cy * _grid_w
		for k in range(_grid_start[row + x0], _grid_start[row + x1 + 1]):
			var e: RogueEnemy = _grid_items[k]
			if e.alive:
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
	h.add_all([tick, gold, exp, kills, base_hp, _next_id, entities.size()])
	h.add_all([level, exp_needed, exp_per_sec, gold_per_sec, pending_choices.size()])
	for ch in pending_choices:
		for o in ch:
			h.add(_levelup_ids.find(o))
	var ids: Array = buy_counts.keys()
	ids.sort()
	for k in ids:
		h.add(buy_counts[k])
	var modes: Array = dmg_bonus.keys()
	modes.sort()
	for k in modes:
		h.add(dmg_bonus[k])
	for e in entities:
		h.add_all(e.state_ints())
	h.add(content_hash())
	h.add(map.fingerprint() if map != null else 0)
	var ticks: Array = _pending.keys()
	ticks.sort()
	for t in ticks:
		var cmds: Array = _pending[t].duplicate()
		cmds.sort_custom(RogueSimWorld._command_order)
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
		var h := StateHash.new()
		h.add_string(JSON.stringify(rules, "", true))
		h.add_string(JSON.stringify(shop_defs, "", true))
		_content_hash = h.value()
		if _content_hash == 0:
			_content_hash = 1
	return _content_hash

static func content_hash_of(p_rules: Dictionary, p_shop: Dictionary) -> int:
	var h := StateHash.new()
	h.add_string(JSON.stringify(p_rules, "", true))
	h.add_string(JSON.stringify(p_shop, "", true))
	return h.value()

## Vollstaendiger Zustand (Resync, ADR-0014). Rules/Shop gehoeren nicht dazu (Handshake).
func to_dict() -> Dictionary:
	var ents := []
	for e in entities:
		ents.append(e.to_dict())
	var pend := {}
	for t in _pending:
		pend[t] = _pending[t].map(func(c): return c.to_dict())
	return {
		"seed": run_seed, "tick": tick, "gold": gold, "exp": exp, "kills": kills, "base_hp": base_hp,
		"level": level, "exp_needed": exp_needed, "exp_per_sec": exp_per_sec, "gold_per_sec": gold_per_sec,
		"pending_choices": pending_choices.duplicate(true), "buy_counts": buy_counts.duplicate(),
		"dmg_bonus": dmg_bonus.duplicate(), "prices": _prices.duplicate(), "next_id": _next_id,
		"rng": rng.get_state(), "entities": ents, "pending": pend,
	}

const _TOP_INTS := ["seed", "tick", "gold", "exp", "kills", "base_hp", "level", "exp_needed", "exp_per_sec",
	"gold_per_sec", "next_id"]
const _TOP_ARRAYS := ["pending_choices", "entities"]
const _TOP_DICTS := ["buy_counts", "dmg_bonus", "prices", "rng", "pending"]
## Pflicht-Integerfelder je Entity-Art (zusaetzlich "id" int, "alive" bool).
const _ENTITY_INTS := {
	"wave_director": ["wave", "next"],
	"enemy": ["idx", "sub", "hp", "max_hp", "spd", "rem", "dmg", "x", "y", "road"],
	"tower": ["cx", "cy", "owner", "level", "cooldown", "cd_left", "damage", "range", "radius", "dmg_rem"],
	"utility": ["cx", "cy", "owner", "level", "cooldown", "cd_left", "amount"],
}

const _SNAP_MAX_ENTRIES := 1 << 20   ## Obergrenze fuer Listen im Snapshot (Schutz vor Speicher-/Zeitbomben)
const _SNAP_MAX_LEVEL := 100000      ## Obergrenze Upgrade-Stufe (Preistabelle waechst linear damit)

static func _in(v: Variant, lo: int, hi: int) -> bool:
	return v is int and v >= lo and v <= hi

## Prueft einen (nicht vertrauenswuerdigen) Snapshot auf Struktur, Wertebereiche und Verweise (Shop-
## Definitionen, Level-up-Optionen aus `p_rules`). Einzige Pruefstelle fuer Snapshots (#142).
## Gibt "" zurueck, wenn gueltig, sonst eine Fehlerbeschreibung. Alles, was die Karte braucht
## (Strassen, Kacheln), prueft `_map_error` in from_dict.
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
	for key in ["gold", "exp", "kills", "exp_per_sec", "gold_per_sec"]:
		if not _in(d[key], 0, Fx.SAT):
			return "Feld %s ausserhalb [0, 2^40]" % key
	if not (_in(d["tick"], 0, Fx.SAT) and _in(d["level"], 1, Fx.SAT) and _in(d["exp_needed"], 0, Fx.SAT)
			and _in(d["base_hp"], -Fx.SAT, Fx.SAT) and _in(d["next_id"], 1, Fx.SAT)):
		return "Kopfwerte ausserhalb des Wertebereichs"
	if d["pending_choices"].size() > _SNAP_MAX_ENTRIES or d["entities"].size() > _SNAP_MAX_ENTRIES:
		return "Snapshot zu gross"
	var known_opts := {}
	for o in p_rules.get("levelup", {}).get("options", []):
		known_opts[o.get("id")] = true
	for ch in d["pending_choices"]:
		if not (ch is Array and ch.size() == 3):
			return "pending_choices: ungueltige Wahl"
		for o in ch:
			if not o is String:
				return "pending_choices: Option kein String"
			if not p_rules.is_empty() and not known_opts.has(o):
				return "pending_choices: unbekannte Option '%s'" % o.left(32)
	for k in d["buy_counts"]:
		if not (k is String and p_shop.has(k) and _in(d["buy_counts"][k], 0, Fx.SAT)):
			return "buy_counts: ungueltiger Eintrag"
	for k in d["prices"]:
		if not (k is String and p_shop.has(k) and _in(d["prices"][k], 0, Fx.SAT)):
			return "prices: ungueltiger Eintrag"
	for k in d["dmg_bonus"]:
		if not (k is String and k.length() <= 64 and _in(d["dmg_bonus"][k], 0, DMG_BONUS_MAX)):
			return "dmg_bonus: ungueltiger Eintrag"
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
			if not (_in(ed["wave"], 0, Fx.SAT) and _in(ed["next"], 0, Fx.SAT)):
				return "wave_director: wave/next ausserhalb des Wertebereichs"
			for q in ed["queue"]:
				if not (q is Array and q.size() == 3 and _in(q[0], 0, Fx.SAT) and _in(q[1], 0, _SNAP_MAX_ENTRIES)
						and _in(q[2], 0, Fx.SAT)):
					return "wave_director: ungueltiger Queue-Eintrag"
			for h in ed["hp"]:
				if not _in(h, 0, Fx.SAT):
					return "wave_director: ungueltige HP-Tabelle"
		elif kind == "enemy":
			for f in ["hp", "max_hp", "spd", "dmg"]:
				if not _in(ed[f], 0, Fx.SAT):
					return "enemy: %s ausserhalb [0, 2^40]" % f
			if not (_in(ed["road"], 0, _SNAP_MAX_ENTRIES) and _in(ed["idx"], 0, _SNAP_MAX_ENTRIES)
					and _in(ed["sub"], 0, Fx.ONE - 1) and _in(ed["rem"], 0, TICKS_PER_SECOND - 1)):
				return "enemy: Fortschritt ausserhalb des Wertebereichs"
		else:
			var def_id = ed.get("def")
			if not (def_id is String and p_shop.has(def_id) and p_shop[def_id].get("kind") == kind):
				return "Entity %s: unbekannte Definition" % kind
			if not (_in(ed["level"], 0, _SNAP_MAX_LEVEL) and _in(ed["cooldown"], 0, Fx.SAT)
					and _in(ed["cd_left"], 0, Fx.SAT) and _in(ed["owner"], 0, 15)
					and _in(ed["cx"], 0, 1 << 16) and _in(ed["cy"], 0, 1 << 16)):
				return "Entity %s: Wert ausserhalb des Wertebereichs" % kind
			if kind == "tower" and not _in(ed["dmg_rem"], 0, 999):
				return "tower: dmg_rem ausserhalb [0, 999]"
			for f in ["damage", "amount", "radius"]:
				if ed.has(f) and not _in(ed[f], 0, Fx.SAT):
					return "Entity %s: %s ausserhalb [0, 2^40]" % [kind, f]
			if ed.has("range") and not _in(ed["range"], 0, RogueBuilding.RANGE_CAP):
				return "Entity %s: range ausserhalb [0, RANGE_CAP]" % kind
	if directors != 1:
		return "Snapshot braucht genau einen wave_director"
	return ""

## Karten-abhaengige Pruefung (Strassen-/Kachelindizes), nach `setup` der Karte.
static func _map_error(d: Dictionary, m: RogueMapDef) -> String:
	var roads_n := m.roads.size()
	var cells := {}
	for ed in d["entities"]:
		match ed["kind"]:
			"enemy":
				if ed["road"] >= roads_n:
					return "Gegner mit ungueltiger Strasse"
				if ed["idx"] > m.roads[ed["road"]].size() - 2:
					return "Gegner ausserhalb der Strasse (idx)"
			"wave_director":
				for q in ed["queue"]:
					if q[1] >= roads_n:
						return "Director-Queue mit ungueltiger Strasse"
			_:
				if ed["cx"] >= m.width or ed["cy"] >= m.height:
					return "Gebaeude ausserhalb der Karte"
				var c := Vector2i(ed["cx"], ed["cy"])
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
static func from_dict(d: Dictionary, p_rules: Dictionary, p_shop: Dictionary) -> RogueSimWorld:
	var err := snapshot_error(d, p_shop, p_rules)
	if err != "":
		push_warning("Snapshot abgelehnt: " + err)
		return null
	var w := RogueSimWorld.new(d["seed"])
	w.setup(p_rules, p_shop)   # erzeugt Karte (deterministisch aus dem Seed)
	err = _map_error(d, w.map)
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
	w.gold = d["gold"]
	w.exp = d["exp"]
	w.kills = d["kills"]
	w.base_hp = d["base_hp"]
	w.level = d["level"]
	w.exp_needed = d["exp_needed"]
	w.exp_per_sec = d["exp_per_sec"]
	w.gold_per_sec = d["gold_per_sec"]
	w.pending_choices = d["pending_choices"].duplicate(true)
	w.buy_counts = d["buy_counts"].duplicate()
	w.dmg_bonus = d["dmg_bonus"].duplicate()
	w._prices = d["prices"].duplicate()
	w._next_id = d["next_id"]
	w.rng.set_state(d["rng"])
	for ed in d["entities"]:
		var e: RogueSimEntity
		match ed["kind"]:
			"wave_director":
				e = RogueWaveDirector.new(p_rules["wave"])
				w.director = e
			"enemy":
				e = RogueEnemy.new(w.map.roads[ed["road"]], 0, 1000, 1, ed["road"])
			"tower":
				e = RogueTower.new(p_shop[ed["def"]], Vector2i(ed["cx"], ed["cy"]), ed["owner"])
			"utility":
				e = RogueUtility.new(p_shop[ed["def"]], Vector2i(ed["cx"], ed["cy"]), ed["owner"])
		e.load_dict(ed)
		if e is RogueEnemy:
			e._update_pos()   # Position aus idx/sub ableiten (x/y des Snapshots sind nicht massgeblich)
		w._register(e)
		if e is RogueBuilding:
			w._building_cells[e.cell] = e.id
	w._pending = pending
	return w
