class_name HeroBot
extends RefCounted
## Computerspieler der Hero-Sim (ADR-0026, H3): spielt als Sim-Akteur in `HeroWorld.step` (wie `TdBot` in `VersusWorld`), nie ueber
## Commands. So laufen Solo und Koop denselben Pfad und alle Peers rechnen dieselben Entscheidungen. Held verteidigt die eigene Lane,
## lernt/wirkt Faehigkeiten, sendet Einheiten, kauft Verbesserungen. Kein Zufall; Entscheidungen haengen nur vom Weltzustand ab,
## einziger eigener Zustand ist `HeroWorld.bot_rounds` (im Hash/Snapshot). Platzhalter-KI (H4 verbessert sie).

const THINK_EVERY := 10          ## Ticks zwischen zwei Entscheidungen je Bot
const UPGRADE_ORDER := ["up_hero_life", "up_unit_life", "up_hero_damage", "up_income", "up_unit_damage", "up_hero_armor", "up_unit_armor"]

static func decide(w: HeroWorld, pos: int) -> void:
	if w.is_over():
		return
	var player := w.players[pos]
	_learn(w, pos, player)
	if w.heroes[pos].alive:
		_fight(w, pos, player)
	_spend(w, pos, player)

static func _learn(w: HeroWorld, pos: int, player: int) -> void:
	var h := w.heroes[pos]
	if h.points < 1:
		return
	var abs: Array = w.hero_def(pos)["abilities"]
	for i in [3, 0, 1, 2]:   # Ultimate zuerst, dann die erste Faehigkeit
		var ab: Dictionary = abs[i]
		if h.ranks[i] < int(ab["max_rank"]) and h.level >= int(ab["req_level"]) + int(ab["req_step"]) * h.ranks[i]:
			w.try_learn(player, i)
			return

## Naechste Einheit, die das Team des Spielers angreift (null ohne).
static func _nearest_unit(w: HeroWorld, pos: int) -> HeroUnit:
	var h := w.heroes[pos]
	var team := w.team_of_pos(pos)
	var best: HeroUnit = null
	var best_d := 1 << 60
	for u in w.units:
		if u.alive and u.team == team:
			var d := HeroMath.dist2(h.x, h.y, u.x, u.y)
			if d < best_d:
				best_d = d
				best = u
	return best

static func _fight(w: HeroWorld, pos: int, player: int) -> void:
	var h := w.heroes[pos]
	var target := _nearest_unit(w, pos)
	var rally := _rally(w, pos)
	if target == null:
		if HeroMath.dist2(h.x, h.y, rally.x, rally.y) > 40000:
			w.try_move(player, rally.x, rally.y)
		return
	var close := 0
	var team := w.team_of_pos(pos)
	for u in w.units:
		if u.alive and u.team == team and HeroMath.dist2(h.x, h.y, u.x, u.y) <= 360000:
			close += 1
	var mana := h.mana
	var abs: Array = w.hero_def(pos)["abilities"]
	for i in HeroActor.RANKS:
		var ab: Dictionary = abs[i]
		var rank: int = h.ranks[i]
		if rank < 1 or ab["kind"] == "passive" or h.cds[i] > 0:
			continue
		var cost := HeroMath.rank_val(ab, "mana", rank)
		if cost > mana:
			continue
		var fire := false
		match ab["kind"]:
			"blast":
				fire = HeroMath.dist2(h.x, h.y, target.x, target.y) <= int(ab["range"]) * int(ab["range"])
			"nova":
				var r := HeroMath.rank_val(ab, "radius", rank)
				fire = HeroMath.dist2(h.x, h.y, target.x, target.y) <= r * r
			"heal":
				fire = h.hp * 2 < w.hero_max_hp(pos)
			"buff":
				fire = close >= 2
		if fire and w.try_cast(player, i, target.x, target.y):
			mana -= cost
	# Naehern, bis die Waffenreichweite reicht (Nahkaempfer laufen hin, Fernkaempfer bleiben stehen)
	var rg := int(w.hero_def(pos)["range"])
	if HeroMath.dist2(h.x, h.y, target.x, target.y) > rg * rg * 8 / 10 and not h.moving:
		w.try_move(player, target.x, target.y)
	elif h.moving and HeroMath.dist2(h.x, h.y, target.x, target.y) <= rg * rg * 5 / 10:
		w.try_move(player, h.x, h.y)

## Sammelpunkt: Lane-Punkt kurz vor dem Zusammenfluss (Zentikacheln, Weltkoordinaten).
static func _rally(w: HeroWorld, pos: int) -> Vector2i:
	var lane := w.lane_of_pos(pos)
	var p := w.map.point_at(lane, maxi(w.map.lane_len[lane] - 1200, 0))
	return Vector2i(p.x + w.map.team_dx(w.team_of_pos(pos)), p.y)

## Einheitentypen nach Feld `order`, dann id.
static func _unit_order(w: HeroWorld) -> Array[String]:
	var ids: Array[String] = []
	for id in w.unit_ids:
		ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		var oa := int(w.shop_defs[a].get("order", 0))
		var ob := int(w.shop_defs[b].get("order", 0))
		return oa < ob if oa != ob else a < b)
	return ids

static func _spend(w: HeroWorld, pos: int, player: int) -> void:
	var n := w.bot_rounds[pos]
	var gold := w.golds[pos]
	if n % 3 == 2:   # jede dritte Entscheidung Verbesserung
		for id in UPGRADE_ORDER:
			if not w.shop_defs.has(id):
				continue
			var lvl := w.upgrade_level(player, id)
			var costs: Array = w.shop_defs[id]["costs"]
			if lvl < costs.size() and gold >= int(costs[lvl]) and w.try_upgrade(player, id):
				w.bot_rounds[pos] = n + 1
				return
	var tg: Array[int] = []
	var mine := w.team_of_pos(pos)
	for tpos in w.players.size():
		var t := w.team_of_pos(tpos)
		if t != mine and w.is_team_alive(t):
			tg.append(tpos)
	if tg.is_empty():
		return
	var tpos: int = tg[n % tg.size()]
	var best := ""
	var best_cost := 0
	var room: int = int(w.rules["queue_max"]) - w.queues[tpos].size() / 2
	for id in _unit_order(w):
		var cost := int(w.shop_defs[id]["cost"])
		if room >= 1 and cost <= gold and cost * 2 <= gold + 10 and cost > best_cost:
			best = id
			best_cost = cost
	if best != "" and w.try_send(player, best, 1, w.players[tpos]):
		w.bot_rounds[pos] = n + 1
