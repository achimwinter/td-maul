class_name TdBot
extends RefCounted
## Bot fuer Balancing-Laeufe. Spielt ausschliesslich ueber Commands (BuyCommand, UpgradeCommand,
## ChooseLevelUpCommand) und liest nur oeffentlichen Sim-Zustand. Der Bot hat einen eigenen
## RandomNumberGenerator (nicht Teil der Sim, nur fuer Strategie "random").

const DECISION_EVERY := 10   ## Ticks zwischen Entscheidungsrunden (0,5 s)
const MAX_ACTIONS := 24      ## Aktionen pro Runde

## weights: Ziel-Verhaeltnis der Kaeufe je Gebaeudetyp. upgrade_share: Promille der Ausgaben fuer Upgrades.
## levelup: Prioritaetenliste (erste verfuegbare Option wird gewaehlt).
const STRATEGIES := {
	"towers_first": {
		"weights": {"single": 4, "area": 2, "gold_gen": 1, "exp_gen": 0}, "upgrade_share": 450,
		"levelup": ["dmg_single", "dmg_area", "gold_per_sec", "exp_per_sec"], "first": ["single", "single"]},
	"economy_first": {
		"weights": {"single": 1, "area": 1, "gold_gen": 4, "exp_gen": 3}, "upgrade_share": 300,
		"levelup": ["gold_per_sec", "exp_per_sec", "dmg_single", "dmg_area"], "first": ["single", "gold_gen", "gold_gen"]},
	"balanced": {
		"weights": {"single": 3, "area": 2, "gold_gen": 2, "exp_gen": 1}, "upgrade_share": 400,
		"levelup": ["dmg_single", "gold_per_sec", "dmg_area", "exp_per_sec"], "first": ["single", "single", "gold_gen"]},
	"area_heavy": {
		"weights": {"single": 1, "area": 5, "gold_gen": 1, "exp_gen": 1}, "upgrade_share": 450,
		"levelup": ["dmg_area", "gold_per_sec", "dmg_single", "exp_per_sec"], "first": ["single", "area"]},
	"upgrade_heavy": {
		"weights": {"single": 3, "area": 1, "gold_gen": 1, "exp_gen": 0}, "upgrade_share": 750,
		"levelup": ["dmg_single", "dmg_area", "gold_per_sec", "exp_per_sec"], "first": ["single", "single"]},
	"eco_then_defense": {
		"weights": {"single": 1, "area": 0, "gold_gen": 4, "exp_gen": 2}, "switch_wave": 8,
		"late_weights": {"single": 4, "area": 2, "gold_gen": 0, "exp_gen": 0}, "upgrade_share": 400,
		"levelup": ["gold_per_sec", "dmg_single", "dmg_area", "exp_per_sec"], "first": ["single", "gold_gen", "gold_gen"]},
	"random": {
		"weights": {}, "upgrade_share": 0, "levelup": [], "first": []},
}

var world: SimWorld
var strategy: Dictionary
var is_random := false
var rng := RandomNumberGenerator.new()
var seq := 0
var spent_build := 0
var spent_upgrade := 0
var _tower_slots: Array[Vector2i] = []
var _util_slots: Array[Vector2i] = []
var _first_idx := 0
var _fixed_items: Array = []

func _init(p_world: SimWorld, strategy_name: String, bot_seed: int, overrides: Dictionary = {}) -> void:
	world = p_world
	strategy = STRATEGIES[strategy_name].duplicate(true)
	strategy.merge(overrides, true)
	is_random = strategy_name == "random"
	rng.seed = bot_seed
	_fixed_items = ["area", "exp_gen", "gold_gen", "single"]
	_compute_slots()

## Kachelbewertung: Anzahl Strassenkacheln in Turmreichweite (4 Kacheln).
func _compute_slots() -> void:
	var road_set := {}
	for road in world.map.roads:
		for c in road:
			road_set[c] = true
	var seen := {}
	var scored: Array = []
	var utils: Array = []
	var base := world.map.base
	for c in road_set:
		for dx in range(-3, 4):
			for dy in range(-3, 4):
				var cell: Vector2i = c + Vector2i(dx, dy)
				if seen.has(cell) or not world.map.is_buildable(cell):
					continue
				seen[cell] = true
				var cover := 0
				for ex in range(-4, 5):
					for ey in range(-4, 5):
						if ex * ex + ey * ey <= 16 and road_set.has(cell + Vector2i(ex, ey)):
							cover += 1
				var d: int = absi(cell.x - base.x) + absi(cell.y - base.y)
				if cover >= 6:
					scored.append([-cover * 1000 + d, cell.x, cell.y])
				if cover <= 2 and d <= 16:
					utils.append([d, cell.x, cell.y])
	scored.sort()
	utils.sort()
	for s in scored:
		_tower_slots.append(Vector2i(s[1], s[2]))
	for u in utils:
		_util_slots.append(Vector2i(u[1], u[2]))

func _slot_for(item: String) -> Vector2i:
	var list := _tower_slots if world.shop_defs[item]["kind"] == "tower" else _util_slots
	for c in list:
		if world.can_build_at(c):
			return c
	# Fallback: Turmslots fuer Hilfsgebaeude und umgekehrt
	for c in (_util_slots if list == _tower_slots else _tower_slots):
		if world.can_build_at(c):
			return c
	return Vector2i(-1, -1)

func _submit(c: Command) -> void:
	seq += 1
	world.submit(c)

## Eine Entscheidungsrunde. Wirkt auf die Commands des aktuellen Ticks.
func decide() -> void:
	_levelups()
	var budget := world.gold   # Commands wirken erst beim naechsten step; selbst mitrechnen
	for i in MAX_ACTIONS:
		var a := _next_action()
		if a.is_empty():
			break
		if a["cost"] > budget:
			break
		budget -= a["cost"]
		if a["type"] == "buy":
			spent_build += a["cost"]
			_submit(BuyCommand.make(0, world.tick, seq, a["item"], a["cell"]))
			_pending_buy(a["item"])
		else:
			spent_upgrade += a["cost"]
			_submit(UpgradeCommand.make(0, world.tick, seq, a["building"], a["stat"]))
			_pending_up(a["building"])

## Lokale Zaehler, weil Commands erst im step() wirken (Preis steigt erst dann).
var _extra_buys: Dictionary = {}
var _extra_ups: Dictionary = {}
var _claimed: Dictionary = {}
var _last_tick := -1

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

func _buy_cost(item: String) -> int:
	var p := world.price_of(item)
	for i in _extra_buys.get(item, 0):
		p = maxi(p + 1, p * int(world.shop_defs[item]["cost_growth_permille"]) / 1000)
	return p

func _up_cost(b: Building) -> int:
	var def: Dictionary = world.shop_defs[b.def_id]
	var p: int = def["upgrade_cost"]
	for i in b.level + _extra_ups.get(b.id, 0):
		p = maxi(p + 1, p * int(def["upgrade_growth_permille"]) / 1000)
	return p

func _buildings() -> Array:
	var out := []
	for e in world.entities:
		if e is Building:
			out.append(e)
	return out

func _count(item: String) -> int:
	return world.buy_counts.get(item, 0) + _extra_buys.get(item, 0)

func _next_action() -> Dictionary:
	_begin_round()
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
	var want_upgrade: bool = not blds.is_empty() and spent_upgrade * 1000 < strategy["upgrade_share"] * total_spent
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
	if strategy.has("switch_wave") and world.wave_number() >= strategy["switch_wave"]:
		return strategy["late_weights"]
	return strategy["weights"]

func _buy_action(item: String) -> Dictionary:
	var cell := _slot_for(item)
	if cell.x < 0:
		return {}
	# Reservierte Kachel fuer diese Runde (can_build_at kennt noch nicht gekaufte Gebaeude nicht)
	if _claimed.has(cell):
		for c in _tower_slots + _util_slots:
			if world.can_build_at(c) and not _claimed.has(c):
				cell = c
				break
	_claimed[cell] = true
	return {"type": "buy", "item": item, "cell": cell, "cost": _buy_cost(item)}

func _upgrade_action(blds: Array) -> Dictionary:
	var cfg: Dictionary = world.rules["upgrades"]
	var best: Building = null
	var best_lvl := 1 << 30
	for b in blds:
		var lvl: int = b.level + _extra_ups.get(b.id, 0)
		if lvl < best_lvl and _pick_stat(b, lvl, cfg) != "":
			best = b
			best_lvl = lvl
	if best == null:
		return {}
	return {"type": "up", "building": best.id, "stat": _pick_stat(best, best_lvl, cfg), "cost": _up_cost(best)}

func _pick_stat(b: Building, lvl: int, cfg: Dictionary) -> String:
	var order: Array = ["power", "power", "cooldown", "range"] if b is Tower else ["power", "cooldown"]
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
	var b: Building = blds[rng.randi() % blds.size()]
	var stats := ["power", "cooldown", "range"]
	var stat: String = stats[rng.randi() % 3]
	if (stat == "range" and b is Utility) or (stat == "cooldown" and b.cooldown <= world.rules["upgrades"]["min_cooldown"]):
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
		_submit(ChooseLevelUpCommand.make(0, world.tick, seq, idx))

## Ein ganzes Spiel. Gibt Kennzahlen zurueck.
static func play(rules: Dictionary, shop: Dictionary, run_seed: int, strategy_name: String, max_ticks: int, overrides: Dictionary = {}) -> Dictionary:
	var w := SimWorld.new(run_seed)
	w.setup(rules, shop)
	var bot := TdBot.new(w, strategy_name, run_seed * 31 + 7, overrides)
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
