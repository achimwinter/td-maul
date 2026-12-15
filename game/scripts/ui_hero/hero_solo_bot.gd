class_name HeroSoloBot
extends RefCounted
## Computergegner fuer das Solo-Spiel (H2): spielt Spieler der Sim ueber Commands wie ein Mensch (Held verteidigt die eigene
## Lane, Fertigkeiten lernen und wirken, Einheiten senden, Verbesserungen kaufen). Reine Logik, rein lesend auf der Sim;
## der Controller reicht die Commands an `HeroWorld.submit` weiter. Kein Zufall: Entscheidungen haengen nur vom Zustand ab.
## Platzhalter-KI (H4 ersetzt sie durch echte Bots).

const THINK_EVERY := 10          ## Ticks zwischen zwei Entscheidungen je Bot
const INPUT_DELAY := 2
const UPGRADE_ORDER := ["up_hero_life", "up_unit_life", "up_hero_damage", "up_income", "up_unit_damage", "up_hero_armor", "up_unit_armor"]

var _next: Dictionary = {}       ## Spieler-id -> naechster Entscheidungs-Tick
var _seq := 0
var _round: Dictionary = {}      ## Spieler-id -> Zaehler fuer Kauf-/Zielwechsel

## Commands des Spielers `player` fuer den aktuellen Tick (leer, solange noch nicht wieder dran).
func think(w: HeroWorld, player: int) -> Array[Command]:
	var out: Array[Command] = []
	var pos := w.players.find(player)
	if pos < 0 or not w.is_team_alive(w.team_of_pos(pos)) or w.is_over():
		return out
	if w.tick < int(_next.get(player, 0)):
		return out
	_next[player] = w.tick + THINK_EVERY
	var t := w.tick + INPUT_DELAY
	var h := w.heroes[pos]
	_learn(w, pos, player, t, out)
	if h.alive:
		_fight(w, pos, player, t, out)
	_spend(w, pos, player, t, out)
	return out

func _cmd(c: Command, player: int, t: int, out: Array[Command]) -> void:
	c.player_id = player
	c.tick = t
	c.seq = _seq
	_seq += 1
	out.append(c)

func _learn(w: HeroWorld, pos: int, player: int, t: int, out: Array[Command]) -> void:
	var h := w.heroes[pos]
	if h.points < 1:
		return
	for i in [3, 0, 1, 2]:   # Ultimate zuerst, dann die erste Faehigkeit
		var st := HeroHudModel.ability_state(w, pos, i)
		if st["can_learn"]:
			_cmd(LearnAbilityCommand.make(player, t, 0, i), player, t, out)
			return

## Naechste Einheit, die das Team des Spielers angreift (null ohne).
func _nearest_unit(w: HeroWorld, pos: int) -> HeroUnit:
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

func _fight(w: HeroWorld, pos: int, player: int, t: int, out: Array[Command]) -> void:
	var h := w.heroes[pos]
	var target := _nearest_unit(w, pos)
	var rally := _rally(w, pos)
	if target == null:
		if HeroMath.dist2(h.x, h.y, rally.x, rally.y) > 40000:
			_cmd(MoveHeroCommand.make(player, t, 0, rally.x, rally.y), player, t, out)
		return
	var close := 0
	for u in w.units:
		if u.alive and u.team == w.team_of_pos(pos) and HeroMath.dist2(h.x, h.y, u.x, u.y) <= 360000:
			close += 1
	var mana := h.mana
	for i in HeroActor.RANKS:
		var st := HeroHudModel.ability_state(w, pos, i)
		if not st["ready"] or st["cost"] > mana:
			continue
		var ab: Dictionary = w.hero_def(pos)["abilities"][i]
		var rank: int = h.ranks[i]
		var fire := false
		match st["kind"]:
			"blast":
				fire = HeroMath.dist2(h.x, h.y, target.x, target.y) <= int(ab["range"]) * int(ab["range"])
			"nova":
				fire = HeroMath.dist2(h.x, h.y, target.x, target.y) <= HeroMath.rank_val(ab, "radius", rank) * HeroMath.rank_val(ab, "radius", rank)
			"heal":
				fire = h.hp * 2 < w.hero_max_hp(pos)
			"buff":
				fire = close >= 2
		if fire:
			mana -= st["cost"]
			_cmd(CastAbilityCommand.make(player, t, 0, i, target.x, target.y), player, t, out)
	# Naehern, bis die Waffenreichweite reicht (Nahkaempfer laufen hin, Fernkaempfer bleiben stehen)
	var rg := int(w.hero_def(pos)["range"])
	if HeroMath.dist2(h.x, h.y, target.x, target.y) > rg * rg * 8 / 10 and not h.moving:
		_cmd(MoveHeroCommand.make(player, t, 0, target.x, target.y), player, t, out)
	elif h.moving and HeroMath.dist2(h.x, h.y, target.x, target.y) <= rg * rg * 5 / 10:
		_cmd(MoveHeroCommand.make(player, t, 0, h.x, h.y), player, t, out)

## Sammelpunkt: Lane-Punkt kurz vor dem Zusammenfluss (Zentikacheln, Weltkoordinaten).
func _rally(w: HeroWorld, pos: int) -> Vector2i:
	var lane := w.lane_of_pos(pos)
	var p := w.map.point_at(lane, maxi(w.map.lane_len[lane] - 1200, 0))
	return Vector2i(p.x + w.map.team_dx(w.team_of_pos(pos)), p.y)

func _spend(w: HeroWorld, pos: int, player: int, t: int, out: Array[Command]) -> void:
	var n := int(_round.get(player, 0))
	var gold := w.golds[pos]
	if n % 3 == 2:   # jede dritte Entscheidung Verbesserung
		for id in UPGRADE_ORDER:
			if not w.shop_defs.has(id):
				continue
			var st := HeroHudModel.upgrade_state(w, player, id)
			if st["enabled"]:
				_cmd(BuyUpgradeCommand.make(player, t, 0, id), player, t, out)
				_round[player] = n + 1
				return
	var tg := HeroHudModel.targets(w, player)
	if tg.is_empty():
		return
	var target: int = tg[n % tg.size()]
	var best := ""
	var best_cost := 0
	for id in HeroHudModel.unit_order(w):
		var st := HeroHudModel.unit_state(w, player, id, 1, target)
		if st["enabled"] and st["cost"] * 2 <= gold + 10 and st["cost"] > best_cost:
			best = id
			best_cost = st["cost"]
	if best != "":
		_cmd(BuyUnitCommand.make(player, t, 0, best, 1, target), player, t, out)
		_round[player] = n + 1
