class_name RogueBot
extends RefCounted
## Bot fuer Balancing-Laeufe. Spielt ausschliesslich ueber Commands (RogueBuyCommand, RogueUpgradeCommand,
## RogueChooseLevelUpCommand) und liest nur oeffentlichen Sim-Zustand. Der Bot hat einen eigenen
## RandomNumberGenerator (nicht Teil der Sim, nur fuer Strategie "random").
##
## Platzierung (alle Strategien ausser "random"): Tuerme dort, wo viele Strassenkacheln in Reichweite liegen,
## mit abnehmendem Ertrag je Strasse (deckt moeglichst alle Strassen ab, kurze Strassen inklusive).
## Flaechenturm: Kacheln mit hoher lokaler Strassendichte (Kurven, parallele Strassen).
## Ausgaben: Zielverhaeltnis je Strategie; ist das Ziel weit weg (> 10 s Einkommen), wird stattdessen
## ein bezahlbares Upgrade/billigeres Gebaeude gekauft. Notfall-Modus nach Lecks: nur Verteidigung.
## "random": zufaellige Gebaeude auf zufaelligen Kacheln, zufaellige Upgrades/Level-ups.

const DECISION_EVERY := 10   ## Ticks zwischen Entscheidungsrunden (0,5 s)
const MAX_ACTIONS := 24      ## Aktionen pro Runde

## weights: Ziel-Verhaeltnis der Kaeufe je Gebaeudetyp. upgrade_share: Promille der Ausgaben fuer Upgrades.
## levelup: Prioritaetenliste (erste verfuegbare Option wird gewaehlt).
## switch_wave/late_weights: ab dieser Welle andere Gewichte.
const STRATEGIES := {
	"towers_first": {
		"weights": {"single": 4, "area": 2, "gold_gen": 1, "exp_gen": 0}, "upgrade_share": 450,
		"levelup": ["dmg_single", "dmg_area", "gold_per_sec", "exp_per_sec"], "first": ["single", "single", "single"]},
	"economy_first": {
		"weights": {"single": 1, "area": 1, "gold_gen": 4, "exp_gen": 3}, "switch_wave": 22,
		"late_weights": {"single": 4, "area": 2, "gold_gen": 0, "exp_gen": 0}, "upgrade_share": 300,
		"levelup": ["gold_per_sec", "exp_per_sec", "dmg_single", "dmg_area"], "first": ["single", "gold_gen", "gold_gen"]},
	"balanced": {
		"weights": {"single": 3, "area": 2, "gold_gen": 2, "exp_gen": 1}, "upgrade_share": 400,
		"levelup": ["dmg_single", "gold_per_sec", "dmg_area", "exp_per_sec"], "first": ["single", "single", "gold_gen"]},
	"area_heavy": {
		"weights": {"single": 1, "area": 5, "gold_gen": 1, "exp_gen": 1}, "upgrade_share": 450,
		"levelup": ["dmg_area", "gold_per_sec", "dmg_single", "exp_per_sec"], "first": ["single", "area"]},
	"upgrade_heavy": {
		"weights": {"single": 3, "area": 1, "gold_gen": 1, "exp_gen": 0}, "upgrade_share": 750,
		"levelup": ["dmg_single", "dmg_area", "gold_per_sec", "exp_per_sec"], "first": ["single", "single", "single"]},
	"eco_then_defense": {
		"weights": {"single": 1, "area": 0, "gold_gen": 4, "exp_gen": 2}, "switch_wave": 8,
		"late_weights": {"single": 4, "area": 2, "gold_gen": 0, "exp_gen": 0}, "upgrade_share": 400,
		"levelup": ["gold_per_sec", "dmg_single", "dmg_area", "exp_per_sec"], "first": ["single", "gold_gen", "gold_gen"]},
	"random": {
		"weights": {}, "upgrade_share": 0, "levelup": [], "first": []},
}

## Notfall: Basis hat in den letzten Wellen Leben verloren -> nur noch Verteidigung kaufen.
const PANIC_WAVES := 3
const PANIC_WEIGHTS := {"single": 3, "area": 2, "gold_gen": 0, "exp_gen": 0}
## Abdeckung einer Strasse (Kacheln), ab der weitere Tuerme dort weniger zaehlen.
const COVER_SCALE := 10.0
const TOWER_RANGE_TILES := 4
const MAX_CANDIDATES := 900

var world: RogueSimWorld
var strategy: Dictionary
var is_random := false
var rng := RandomNumberGenerator.new()
var seq := 0
var spent_build := 0
var spent_upgrade := 0
var _cands: Array = []            ## Kandidatenkacheln: [cell, cnt (je Strasse), dens (je Strasse), dist_base]
var _util_slots: Array[Vector2i] = []
var _road_load: Array = []        ## je Strasse: bereits durch Tuerme abgedeckte Strassenkacheln
var _fixed_items: Array = []
var _last_hp := 0
var _last_leak_wave := -100

## Lokale Zaehler, weil Commands erst im step() wirken (Preis steigt erst dann).
var _extra_buys: Dictionary = {}
var _extra_ups: Dictionary = {}
var _claimed: Dictionary = {}
var _cover_of: Dictionary = {}    ## Zelle -> cnt-Array des zuletzt gewaehlten Turmslots
var _last_tick := -1

func _init(p_world: RogueSimWorld, strategy_name: String, bot_seed: int, overrides: Dictionary = {}) -> void:
	world = p_world
	strategy = STRATEGIES[strategy_name].duplicate(true)
	for k in overrides:
		if String(k).begins_with("w_"):   # Ablation: Gewicht je Gebaeudetyp (Spaetphase bleibt unveraendert)
			strategy["weights"][String(k).substr(2)] = overrides[k]
		else:
			strategy[k] = overrides[k]
	is_random = strategy_name == "random"
	rng.seed = bot_seed
	_fixed_items = ["area", "exp_gen", "gold_gen", "single"]
	_last_hp = world.base_hp
	_compute_slots()

## Kandidaten: je Kachel Strassenkacheln je Strasse in Turmreichweite (cnt) und deren lokale Dichte (dens,
## fuer den Flaechenturm: Kurven/Cluster = viele Strassenkacheln im Radius 2 um die Zielkachel).
func _compute_slots() -> void:
	var n_roads: int = world.map.roads.size()
	for r in n_roads:
		_road_load.append(0.0)
	var owner := {}   # Kachel -> Strassenindex (erste Strasse)
	for r in n_roads:
		for c in world.map.roads[r]:
			if not owner.has(c):
				owner[c] = r
	var density := {}
	for c in owner:
		var d := 0
		for ex in range(-2, 3):
			for ey in range(-2, 3):
				if ex * ex + ey * ey <= 4 and owner.has(c + Vector2i(ex, ey)):
					d += 1
		density[c] = d
	var base: Vector2i = world.map.base
	var seen := {}
	var utils: Array = []
	for c in owner:
		for dx in range(-TOWER_RANGE_TILES, TOWER_RANGE_TILES + 1):
			for dy in range(-TOWER_RANGE_TILES, TOWER_RANGE_TILES + 1):
				var cell: Vector2i = c + Vector2i(dx, dy)
				if seen.has(cell) or not world.map.is_buildable(cell):
					continue
				seen[cell] = true
				var cnt: Array = []
				var dens: Array = []
				for r in n_roads:
					cnt.append(0)
					dens.append(0)
				var total := 0
				for ex in range(-TOWER_RANGE_TILES, TOWER_RANGE_TILES + 1):
					for ey in range(-TOWER_RANGE_TILES, TOWER_RANGE_TILES + 1):
						if ex * ex + ey * ey > TOWER_RANGE_TILES * TOWER_RANGE_TILES:
							continue
						var t: Vector2i = cell + Vector2i(ex, ey)
						if owner.has(t):
							var r: int = owner[t]
							cnt[r] += 1
							dens[r] += density[t]
							total += 1
				var dist: int = absi(cell.x - base.x) + absi(cell.y - base.y)
				if total >= 4:
					_cands.append([cell, cnt, dens, dist, total])
				elif total == 0 and dist <= 30:
					utils.append([dist, cell.x, cell.y])
	utils.sort()
	for u in utils:
		_util_slots.append(Vector2i(u[1], u[2]))
	# Nur die statisch besten Kandidaten behalten (Laufzeit): Gesamtabdeckung, Gleichstand nah an der Basis
	_cands.sort_custom(func(x, y):
		if x[4] != y[4]:
			return x[4] > y[4]
		return x[3] < y[3])
	if _cands.size() > MAX_CANDIDATES:
		_cands.resize(MAX_CANDIDATES)

## Wert einer Kachel fuer einen Turmtyp: Abdeckung je Strasse mit abnehmendem Ertrag.
func _cell_score(cand: Array, area: bool) -> float:
	var arr: Array = cand[2] if area else cand[1]
	var s := 0.0
	for r in arr.size():
		s += float(arr[r]) / (1.0 + _road_load[r] / COVER_SCALE)
	if area:
		s *= 0.4   # dens ist ca. 5x cnt
	return s - float(cand[3]) * 0.01

func _tower_slot(item: String) -> Vector2i:
	if is_random:
		for tries in 200:
			var c: Array = _cands[rng.randi() % _cands.size()]
			if world.can_build_at(c[0]) and not _claimed.has(c[0]):
				return c[0]
		return Vector2i(-1, -1)
	var area: bool = world.shop_defs[item]["mode"] == "area"
	var best_s := -1.0e9
	var best_c: Array = []
	for c in _cands:
		if _claimed.has(c[0]) or not world.can_build_at(c[0]):
			continue
		var sc := _cell_score(c, area)
		if sc > best_s:
			best_s = sc
			best_c = c
	if best_c.is_empty():
		return Vector2i(-1, -1)
	_cover_of[best_c[0]] = best_c[1]
	return best_c[0]

func _slot_for(item: String) -> Vector2i:
	if world.shop_defs[item]["kind"] == "tower":
		return _tower_slot(item)
	if is_random:
		return _tower_slot("single")
	for c in _util_slots:
		if world.can_build_at(c) and not _claimed.has(c):
			return c
	return Vector2i(-1, -1)

func _submit(c: Command) -> void:
	seq += 1
	world.submit(c)

## Geschaetztes Gold-Einkommen pro Sekunde (Minen + Level-up-Bonus).
func _income() -> float:
	var v := float(world.gold_per_sec)
	for b in _buildings():
		if b is RogueUtility and b.def_id == "gold_gen":
			v += float(b.amount) * float(RogueSimWorld.TICKS_PER_SECOND) / float(maxi(1, b.cooldown))
	return v

func _panic() -> bool:
	if is_random:
		return false
	return world.wave_number() - _last_leak_wave <= PANIC_WAVES

## Eine Entscheidungsrunde. Wirkt auf die Commands des aktuellen Ticks.
func decide() -> void:
	_begin_round()
	if world.base_hp < _last_hp:
		_last_leak_wave = world.wave_number()
	_last_hp = world.base_hp
	_levelups()
	var budget := world.gold   # Commands wirken erst beim naechsten step; selbst mitrechnen
	for i in MAX_ACTIONS:
		var a := _next_action()
		if a.is_empty():
			break
		if a["cost"] > budget:
			# Ziel ist weit weg (> ~10 s Einkommen): bezahlbare Alternative (Upgrade, billigeres Gebaeude) kaufen
			if is_random or float(a["cost"] - budget) <= _income() * 10.0:
				break
			a = _affordable_alternative(budget)
			if a.is_empty():
				break
		budget -= a["cost"]
		if a["type"] == "buy":
			spent_build += a["cost"]
			if _cover_of.has(a["cell"]):
				for r in _road_load.size():
					_road_load[r] += _cover_of[a["cell"]][r]
			_submit(RogueBuyCommand.make(0, world.tick, seq, a["item"], a["cell"]))
			_pending_buy(a["item"])
		else:
			spent_upgrade += a["cost"]
			_submit(RogueUpgradeCommand.make(0, world.tick, seq, a["building"], a["stat"]))
			_pending_up(a["building"])

func _affordable_alternative(budget: int) -> Dictionary:
	var up := _upgrade_action(_buildings())
	if not up.is_empty() and up["cost"] <= budget:
		return up
	var weights: Dictionary = _weights()
	var best := ""
	var best_cost := 1 << 60
	for it in _fixed_items:
		if weights.get(it, 0) <= 0:
			continue
		var c := _buy_cost(it)
		if c <= budget and c < best_cost:
			best_cost = c
			best = it
	if best == "":
		return {}
	return _buy_action(best)

func _begin_round() -> void:
	if _last_tick != world.tick:
		_last_tick = world.tick
		_extra_buys.clear()
		_extra_ups.clear()
		_claimed.clear()

func _pending_buy(item: String) -> void:
	_extra_buys[item] = _extra_buys.get(item, 0) + 1

func _pending_up(bid: int) -> void:
	_extra_ups[bid] = _extra_ups.get(bid, 0) + 1

## Preise kommen aus der Sim (Saturation, Wachstum); nur noch nicht wirksame Kaeufe/Upgrades werden aufgerechnet.
func _buy_cost(item: String) -> int:
	var p := world.price_of(item)
	var g := int(world.shop_defs[item]["cost_growth_permille"])
	for i in _extra_buys.get(item, 0):
		p = RogueSimWorld._grow(p, g)
	return p

func _up_cost(b: RogueBuilding) -> int:
	var p := world.upgrade_price(b)
	var g := int(world.shop_defs[b.def_id]["upgrade_growth_permille"])
	for i in _extra_ups.get(b.id, 0):
		p = RogueSimWorld._grow(p, g)
	return p

func _buildings() -> Array:
	var out := []
	for e in world.entities:
		if e is RogueBuilding:
			out.append(e)
	return out

func _count(item: String) -> int:
	return world.buy_counts.get(item, 0) + _extra_buys.get(item, 0)

func _next_action() -> Dictionary:
	if is_random:
		return _random_action()
	var blds := _buildings()
	var total_buys := 0
	var weights: Dictionary = _weights()
	for it in _fixed_items:
		total_buys += _count(it)
	# Eroeffnung
	if total_buys < strategy["first"].size():
		return _buy_action(strategy["first"][total_buys])
	var total_spent := spent_build + spent_upgrade
	var share: int = strategy["upgrade_share"]
	if _panic():
		share = maxi(share, 500)
	var want_upgrade: bool = not blds.is_empty() and spent_upgrade * 1000 < share * total_spent
	if want_upgrade:
		var up := _upgrade_action(blds)
		if not up.is_empty():
			return up
	# Gebaeude mit kleinstem Anteil (count / weight) waehlen
	var best := ""
	var best_ratio := 1 << 60
	for it in _fixed_items:
		var w: int = weights.get(it, 0)
		if w <= 0:
			continue
		var ratio: int = _count(it) * 1000 / w
		if ratio < best_ratio:
			best_ratio = ratio
			best = it
	if best == "":
		return {}
	return _buy_action(best)

func _weights() -> Dictionary:
	if _panic():
		return PANIC_WEIGHTS
	if strategy.has("switch_wave") and world.wave_number() >= strategy["switch_wave"]:
		return strategy["late_weights"]
	return strategy["weights"]

func _buy_action(item: String) -> Dictionary:
	var cell := _slot_for(item)
	if cell.x < 0:
		return {}
	_claimed[cell] = true
	return {"type": "buy", "item": item, "cell": cell, "cost": _buy_cost(item)}

## Gebaeude mit der niedrigsten Stufe (Preis steigt je Stufe); im Notfall nur Tuerme.
func _upgrade_action(blds: Array) -> Dictionary:
	var cfg: Dictionary = world.rules["upgrades"]
	var best: RogueBuilding = null
	var best_lvl := 1 << 30
	var panic := _panic()
	for b in blds:
		if panic and not b is RogueTower:
			continue
		var lvl: int = b.level + _extra_ups.get(b.id, 0)
		if lvl < best_lvl:
			best = b
			best_lvl = lvl
	if best == null:
		return {}
	return {"type": "up", "building": best.id, "stat": _pick_stat(best, best_lvl, cfg), "cost": _up_cost(best)}

func _pick_stat(b: RogueBuilding, lvl: int, cfg: Dictionary) -> String:
	var order: Array = ["power", "power", "cooldown", "range"] if b is RogueTower else ["power", "cooldown"]
	var stat: String = order[lvl % order.size()]
	if stat == "cooldown" and b.cooldown <= cfg["min_cooldown"]:
		stat = "power"
	return stat

func _random_action() -> Dictionary:
	var blds := _buildings()
	if blds.is_empty() or rng.randi() % 2 == 0:
		var items: Array = world.shop_defs.keys()
		items.sort()
		var item: String = items[rng.randi() % items.size()]
		var cell := _slot_for(item)
		if cell.x < 0 or _claimed.has(cell):
			return {}
		_claimed[cell] = true
		return {"type": "buy", "item": item, "cell": cell, "cost": _buy_cost(item)}
	var b: RogueBuilding = blds[rng.randi() % blds.size()]
	var stats := ["power", "cooldown", "range"]
	var stat: String = stats[rng.randi() % 3]
	if (stat == "range" and b is RogueUtility) or (stat == "cooldown" and b.cooldown <= world.rules["upgrades"]["min_cooldown"]):
		stat = "power"
	return {"type": "up", "building": b.id, "stat": stat, "cost": _up_cost(b)}

func _levelups() -> void:
	var n := world.pending_choices.size()
	for k in n:
		var choices: Array = world.pending_choices[k]
		var idx := 0
		if is_random:
			idx = rng.randi() % 3
		else:
			var best := 1 << 30
			for i in 3:
				var rank: int = strategy["levelup"].find(choices[i])
				if rank >= 0 and rank < best:
					best = rank
					idx = i
		_submit(RogueChooseLevelUpCommand.make(0, world.tick, seq, idx))

## Ein ganzes Spiel. Gibt Kennzahlen zurueck.
static func play(rules: Dictionary, shop: Dictionary, run_seed: int, strategy_name: String, max_ticks: int, overrides: Dictionary = {}) -> Dictionary:
	var w := RogueSimWorld.new(run_seed)
	w.setup(rules, shop)
	var bot := RogueBot.new(w, strategy_name, run_seed * 31 + 7, overrides)
	var curve := {}
	var last_wave := 0
	var first_leak := -1
	while w.tick < max_ticks and not w.is_lost():
		if w.tick % DECISION_EVERY == 0:
			bot.decide()
		var wn := w.wave_number()
		if first_leak < 0 and w.base_hp < w.rules["base_hp"]:
			first_leak = wn
		if wn != last_wave:
			last_wave = wn
			curve[wn] = w.gold
		w.step()
	return {
		"strategy": strategy_name, "seed": run_seed, "wave": w.wave_number(), "level": w.level, "kills": w.kills,
		"ticks": w.tick, "capped": not w.is_lost(), "buildings": bot._buildings().size(), "gold": w.gold,
		"spent": bot.spent_build + bot.spent_upgrade, "gold_curve": curve, "first_leak": first_leak, "hash": w.state_hash(),
	}
