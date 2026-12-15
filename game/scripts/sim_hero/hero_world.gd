class_name HeroWorld
extends SimBase
## Hero Line Wars (ADR-0026, CORE_IDEA_HERO_LINE_WARS.md): Teams zu `team_size` Spielern, je Spieler eine Lane und ein direkt
## gesteuerter Held. Einheiten werden nur gekauft und auf die Lane eines gegnerischen Spielers gesendet (erhoeht das
## Einkommen), sie laufen die Lane ab, greifen Helden in Reichweite an und kosten das Zielteam Leben, wenn sie die Basis
## erreichen. Ende: letztes Team. Deterministisch: nur Ganzzahlen (Zentikacheln, Ticks, Promille), feste Reihenfolge
## (Spieler aufsteigend, Einheiten nach Spawn-Id), kein Zufall. Alle Zahlen sind Platzhalter (docs/design/HERO_LINE_WARS_VORSCHLAEGE.md).

const MAX_PLAYERS := 6
const BIG := 1 << 40
const KINDS := ["blast", "nova", "buff", "heal", "passive"]
const SCOPE_STATS := {"hero": ["damage", "armor", "life"], "units": ["life_pm", "damage_pm", "armor"], "economy": ["income"]}
const NEEDED := {"blast": ["radius", "damage", "mana", "cooldown"], "nova": ["radius", "damage", "mana", "cooldown"],
	"buff": ["duration", "mana", "cooldown"], "heal": ["heal", "mana", "cooldown"], "passive": []}

var rules: Dictionary = {}
var shop_defs: Dictionary = {}
var data_err := ""
var map := HeroMap.new()
var hero_ids: Array[String] = []      ## sortierte Helden-ids (Index = `HeroActor.def_idx`)
var unit_ids: Array[String] = []      ## sortierte Einheiten-ids (Index = `HeroUnit.type_idx`)
var upgrade_ids: Array[String] = []   ## sortierte Upgrade-ids
var players: Array[int] = []          ## Spieler-ids aufsteigend; Position = Index der Arrays unten
var team_size := 2
var golds: Array[int] = []
var income_bonus: Array[int] = []     ## dauerhafter Einkommens-Zuwachs durch gesendete Einheiten
var upgrades: Array = []              ## je Spieler Array[int] (Stufe je `upgrade_ids`)
var heroes: Array[HeroActor] = []
var team_lives: Array[int] = []
var eliminated_teams: Array[int] = [] ## Teams in der Reihenfolge des Ausscheidens
var units: Array[HeroUnit] = []
var queues: Array = []                ## je Lane-Besitzer (Position) flache Liste [Typ-Index, Absender, ...]
var spawn_cd: Array[int] = []
var bots: Array[int] = []             ## computergesteuerte Spieler (aufsteigend, Teilmenge von `players`); spielt `HeroBot` in der Sim
var bot_rounds: Array[int] = []       ## je Position: Entscheidungsrunden des Bots (Zustand von `HeroBot`, im Hash/Snapshot)
var next_unit_id := 1
var _team_of: Array[int] = []         ## je Position: Team-Index (`assign_teams`)
var _lane_of: Array[int] = []         ## je Position: Lane (Reihenfolge im Team)
var _pending: Dictionary = {}
var _initial_teams := 0

func _init(p_seed: int = 0) -> void:
	run_seed = p_seed
	HeroCommandCatalog.register_all()

# --- Daten ---------------------------------------------------------------------------------------

static func _int_in(d: Dictionary, key: String, lo: int, hi: int) -> bool:
	return d.get(key) is int and d[key] >= lo and d[key] <= hi

static func _ints(a, min_size: int, lo := 0, hi := 1000000) -> bool:
	if not (a is Array and a.size() >= min_size):
		return false
	for v in a:
		if not (v is int and v >= lo and v <= hi):
			return false
	return true

static func _defs(shop: Dictionary, kind: String) -> Array:
	var out: Array = []
	for k in shop:
		if shop[k] is Dictionary and shop[k].get("kind") == kind:
			out.append(shop[k])
	out.sort_custom(func(a, b): return str(a["id"]) < str(b["id"]))
	return out

static func data_error(p_rules: Dictionary, p_shop: Dictionary) -> String:
	for k in ["players", "team_size", "max_teams", "start_gold", "base_income", "income_every", "team_lives", "spawn_every", "queue_max", "max_send"]:
		if not _int_in(p_rules, k, 0 if k in ["start_gold", "base_income"] else 1, 1000000):
			return "rules.%s fehlt/ungueltig" % k
	var me := HeroMap.data_error(p_rules.get("map"))
	if me != "":
		return me
	var lanes: int = p_rules["map"]["lanes"].size()
	if p_rules["team_size"] > lanes or p_rules["max_teams"] > 3:
		return "rules.team_size > Lanes oder max_teams > 3"
	if p_rules["players"] > p_rules["team_size"] * p_rules["max_teams"] or p_rules["players"] > MAX_PLAYERS:
		return "rules.players zu gross"
	var h = p_rules.get("hero")
	if not (h is Dictionary and _int_in(h, "max_level", 2, 30) and _int_in(h, "respawn_base", 0, 100000) \
			and _int_in(h, "respawn_per_level", 0, 100000) and _int_in(h, "regen_every", 1, 1000) and _int_in(h, "armor_scale", 1, 1000)):
		return "rules.hero fehlt/ungueltig"
	if not (_ints(h.get("xp"), h["max_level"] - 1, 1) and h["xp"].size() == h["max_level"] - 1):
		return "rules.hero.xp fehlt/ungueltig"
	for i in range(1, h["xp"].size()):
		if h["xp"][i] <= h["xp"][i - 1]:
			return "rules.hero.xp nicht aufsteigend"
	var heroes_d := _defs(p_shop, "hero")
	if heroes_d.is_empty():
		return "keine Helden"
	for d in heroes_d:
		var e := _hero_error(d, h["max_level"])
		if e != "":
			return e
	var units_d := _defs(p_shop, "unit")
	if units_d.is_empty():
		return "keine Einheiten"
	for d in units_d:
		for k in ["cost", "hp", "attack_cd", "speed", "range", "leak"]:
			if not _int_in(d, k, 1, 1000000):
				return "Einheit %s: %s fehlt/ungueltig" % [d["id"], k]
		for k in ["damage", "armor", "income", "bounty", "xp"]:
			if not _int_in(d, k, 0, 1000000):
				return "Einheit %s: %s fehlt/ungueltig" % [d["id"], k]
	for d in _defs(p_shop, "upgrade"):
		if not (SCOPE_STATS.has(d.get("scope")) and d.get("stat") in SCOPE_STATS[d["scope"]] and _int_in(d, "per_level", 1, 1000000) and _ints(d.get("costs"), 1, 1)):
			return "Upgrade %s ungueltig" % d["id"]
	return ""

static func _hero_error(d: Dictionary, max_level: int) -> String:
	for k in ["hp", "hp_per_level", "mana", "mana_per_level", "damage", "damage_per_level", "armor", "hp_regen", "mana_regen"]:
		if not _int_in(d, k, 0, 1000000):
			return "Held %s: %s fehlt/ungueltig" % [d["id"], k]
	for k in ["attack_cd", "range", "speed"]:
		if not _int_in(d, k, 1, 1000000):
			return "Held %s: %s fehlt/ungueltig" % [d["id"], k]
	if d["hp"] < 1:
		return "Held %s: hp" % d["id"]
	var abs = d.get("abilities")
	if not (abs is Array and abs.size() == HeroActor.RANKS):
		return "Held %s: braucht genau %d Faehigkeiten" % [d["id"], HeroActor.RANKS]
	for a in abs:
		if not (a is Dictionary and a.get("kind") in KINDS and _int_in(a, "max_rank", 1, 5) and _int_in(a, "req_level", 1, max_level) and _int_in(a, "req_step", 0, max_level)):
			return "Held %s: Faehigkeit ungueltig" % d["id"]
		for k in NEEDED[a["kind"]]:
			if not _ints(a.get(k), a["max_rank"]):
				return "Held %s/%s: %s fehlt/ungueltig" % [d["id"], a.get("id"), k]
		if a["kind"] == "blast" and not _int_in(a, "range", 1, 1000000):
			return "Held %s/%s: range" % [d["id"], a.get("id")]
		for k in ["stun", "slow_pm", "slow_ticks", "attack_speed_pm", "damage_pm", "armor", "speed_pm", "invuln", "hp_regen", "mana_regen", "lifesteal_pm", "crit_every", "crit_pm"]:
			if a.has(k) and not _ints(a[k], a["max_rank"]):
				return "Held %s/%s: %s ungueltig" % [d["id"], a.get("id"), k]
	return ""

## false, wenn die Daten ungueltig sind (Grund in `data_err`).
func setup(p_rules: Dictionary, p_shop: Dictionary = {}) -> bool:
	data_err = data_error(p_rules, p_shop)
	if data_err != "":
		push_error("Ungueltige Hero-Daten: " + data_err)
		return false
	rules = p_rules
	shop_defs = p_shop
	map = HeroMap.new()
	map.setup(rules["map"])
	team_size = rules["team_size"]
	hero_ids.clear()
	unit_ids.clear()
	upgrade_ids.clear()
	for d in _defs(shop_defs, "hero"):
		hero_ids.append(d["id"])
	for d in _defs(shop_defs, "unit"):
		unit_ids.append(d["id"])
	for d in _defs(shop_defs, "upgrade"):
		upgrade_ids.append(d["id"])
	var ids: Array = []
	for p in int(rules["players"]):
		ids.append(p)
	_init_players(ids)
	return true

## Teamzuordnung je Position von `ids`: Menschen zuerst, dann Bots (jeweils nach id), in aufeinanderfolgenden Teams; mindestens
## 2 Teams (soweit Spieler da sind), so gleichmaessig wie moeglich, hoechstens `p_team_size` je Team. Ergebnis ausgerichtet an `ids`.
static func assign_teams(ids: Array, p_bots: Array, p_team_size: int, max_teams: int) -> Array[int]:
	var order: Array = []
	var bot_part: Array = []
	for p in ids:
		(bot_part if p_bots.has(p) else order).append(p)
	order.sort()
	bot_part.sort()
	order.append_array(bot_part)
	var n := order.size()
	var out: Array[int] = []
	out.resize(n)
	if n == 0:
		return out
	var t := clampi(maxi(2, (n + p_team_size - 1) / p_team_size), 1, maxi(max_teams, 1))
	var per := (n + t - 1) / t
	for pos in n:
		out[ids.find(order[pos])] = pos / per
	return out

func _init_players(ids: Array, p_bots: Array = []) -> void:
	players.clear()
	bots.clear()
	bot_rounds.clear()
	golds.clear()
	income_bonus.clear()
	upgrades.clear()
	heroes.clear()
	queues.clear()
	spawn_cd.clear()
	units.clear()
	next_unit_id = 1
	_pending.clear()
	eliminated_teams.clear()
	for p in ids:
		players.append(p)
	for p in p_bots:
		if players.has(p) and not bots.has(p):
			bots.append(p)
	bots.sort()
	_team_of = HeroWorld.assign_teams(players, bots, team_size, int(rules["max_teams"]))
	_lane_of.clear()
	for pos in players.size():
		var k := 0
		for q in pos:
			if _team_of[q] == _team_of[pos]:
				k += 1
		_lane_of.append(k % map.lane_count())
		bot_rounds.append(0)
	for i in players.size():
		golds.append(int(rules["start_gold"]))
		income_bonus.append(0)
		var lv: Array[int] = []
		lv.resize(upgrade_ids.size())
		lv.fill(0)
		upgrades.append(lv)
		queues.append([])
		spawn_cd.append(0)
		heroes.append(_new_hero(i, i % hero_ids.size()))
	_initial_teams = team_count()
	team_lives.clear()
	for t in _initial_teams:
		team_lives.append(int(rules["team_lives"]))

func _new_hero(pos: int, def_idx: int) -> HeroActor:
	var h := HeroActor.new()
	h.def_idx = def_idx
	var d: Dictionary = shop_defs[hero_ids[def_idx]]
	h.hp = int(d["hp"])
	h.mana = int(d["mana"])
	h.x = map.spawn.x + map.team_dx(team_of_pos(pos))
	h.y = map.spawn.y
	h.mx = h.x
	h.my = h.y
	return h

## Teilnehmer festlegen (vor Tick 0); Helden zurueck auf Standardwahl (Reihum), Gold/Upgrades zurueckgesetzt.
func set_roster(ids: Array) -> void:
	if tick != 0 or rules.is_empty():
		return
	var keep: Array = []
	for p in ids:
		if p is int and p >= 0 and p < 64 and not keep.has(p):
			keep.append(p)
	keep.sort()
	if keep.is_empty() or keep.size() > mini(MAX_PLAYERS, team_size * int(rules["max_teams"])):
		return
	_init_players(keep)

## Computerspieler festlegen (vor Tick 0, Teilmenge des Rosters): sie spielen in der Sim (`HeroBot`), nie ueber Commands.
## Menschen bilden zuerst Teams, Bots fuellen auf (`assign_teams`); Heldenwahl bleibt erhalten.
func set_bots(ids: Array) -> void:
	if tick != 0 or rules.is_empty():
		return
	var keep: Array = []
	for p in ids:
		if p is int and players.has(p) and not keep.has(p):
			keep.append(p)
	var picks: Array[int] = []
	for h in heroes:
		picks.append(h.def_idx)
	var old := players.duplicate()
	_init_players(old, keep)
	for pos in players.size():
		heroes[pos] = _new_hero(pos, picks[pos])

## Heldenwahl je Spieler (`facs[i]` = Helden-id zu `ids[i]`), vor Tick 0.
func set_factions(ids: Array, facs: Array) -> bool:
	if tick != 0 or ids.size() != facs.size():
		return false
	for i in ids.size():
		if not (ids[i] is int and players.has(ids[i]) and facs[i] is String and hero_ids.has(facs[i])):
			return false
	for i in ids.size():
		var pos := players.find(ids[i])
		heroes[pos] = _new_hero(pos, hero_ids.find(facs[i]))
	return true

# --- Abfragen ------------------------------------------------------------------------------------

func team_count() -> int:
	return (_team_of.max() + 1) if not _team_of.is_empty() else 0

func team_of_pos(pos: int) -> int:
	return _team_of[pos]

func is_bot(player: int) -> bool:
	return bots.has(player)

func team_of(player: int) -> int:
	var i := players.find(player)
	return _team_of[i] if i >= 0 else -1

func lane_of_pos(pos: int) -> int:
	return _lane_of[pos]

func hero_of(player: int) -> HeroActor:
	var i := players.find(player)
	return heroes[i] if i >= 0 else null

func hero_def(pos: int) -> Dictionary:
	return shop_defs[hero_ids[heroes[pos].def_idx]]

func gold_of(player: int) -> int:
	var i := players.find(player)
	return golds[i] if i >= 0 else 0

func is_team_alive(t: int) -> bool:
	return t >= 0 and t < _initial_teams and not eliminated_teams.has(t)

func alive_team_count() -> int:
	return _initial_teams - eliminated_teams.size()

## Ende: mindestens zwei Teams gestartet und nur noch eines uebrig.
func is_over() -> bool:
	return _initial_teams >= 2 and alive_team_count() <= 1

func winner_team() -> int:
	if not is_over():
		return -1
	for t in _initial_teams:
		if not eliminated_teams.has(t):
			return t
	return -1

## Teams, Beste zuerst: noch lebende (nach Leben, dann Index), dann Ausgeschiedene, zuletzt Ausgeschiedene zuerst.
func ranking() -> Array[int]:
	var alive: Array[int] = []
	for t in _initial_teams:
		if not eliminated_teams.has(t):
			alive.append(t)
	alive.sort_custom(func(a: int, b: int) -> bool:
		return team_lives[a] > team_lives[b] if team_lives[a] != team_lives[b] else a < b)
	var out: Array[int] = alive
	for i in range(eliminated_teams.size() - 1, -1, -1):
		out.append(eliminated_teams[i])
	return out

func income_of(player: int) -> int:
	var i := players.find(player)
	return _income_pos(i) if i >= 0 else 0

func _income_pos(pos: int) -> int:
	return int(rules["base_income"]) + income_bonus[pos] + _upg_stat(pos, "economy", "income")

func upgrade_level(player: int, upgrade_id: String) -> int:
	var i := players.find(player)
	var u := upgrade_ids.find(upgrade_id)
	return upgrades[i][u] if i >= 0 and u >= 0 else 0

func _upg_stat(pos: int, scope: String, stat: String) -> int:
	var s := 0
	for u in upgrade_ids.size():
		var d: Dictionary = shop_defs[upgrade_ids[u]]
		if d["scope"] == scope and d["stat"] == stat:
			s += int(d["per_level"]) * upgrades[pos][u]
	return s

func _buff_on(h: HeroActor) -> bool:
	return h.buff_until > tick

func _passive_sum(pos: int, key: String) -> int:
	var h := heroes[pos]
	var s := 0
	var abs: Array = hero_def(pos)["abilities"]
	for i in abs.size():
		if abs[i]["kind"] == "passive" and h.ranks[i] > 0:
			s += HeroMath.rank_val(abs[i], key, h.ranks[i])
	return s

func hero_max_hp(pos: int) -> int:
	return int(hero_def(pos)["hp"]) + int(hero_def(pos)["hp_per_level"]) * (heroes[pos].level - 1) + _upg_stat(pos, "hero", "life")

func hero_max_mana(pos: int) -> int:
	return int(hero_def(pos)["mana"]) + int(hero_def(pos)["mana_per_level"]) * (heroes[pos].level - 1)

func hero_armor(pos: int) -> int:
	var h := heroes[pos]
	return int(hero_def(pos)["armor"]) + _upg_stat(pos, "hero", "armor") + _passive_sum(pos, "armor") + (h.b_arm if _buff_on(h) else 0)

func hero_damage(pos: int) -> int:
	var h := heroes[pos]
	var d := int(hero_def(pos)["damage"]) + int(hero_def(pos)["damage_per_level"]) * (h.level - 1) + _upg_stat(pos, "hero", "damage")
	return d * (1000 + (h.b_dmg if _buff_on(h) else 0)) / 1000

func hero_attack_cd(pos: int) -> int:
	var h := heroes[pos]
	return maxi(1, int(hero_def(pos)["attack_cd"]) * 1000 / (1000 + (h.b_as if _buff_on(h) else 0)))

func hero_speed(pos: int) -> int:
	var h := heroes[pos]
	return maxi(1, int(hero_def(pos)["speed"]) * (1000 + (h.b_spd if _buff_on(h) else 0)) / 1000)

func hero_invulnerable(pos: int) -> bool:
	var h := heroes[pos]
	return _buff_on(h) and h.b_inv == 1

## Naechstes Level braucht `xp_to_next()` kumulative XP; 0 auf Maximallevel.
func xp_to_next(pos: int) -> int:
	var lv := heroes[pos].level
	return 0 if lv >= int(rules["hero"]["max_level"]) else int(rules["hero"]["xp"][lv - 1])

# --- Commands ------------------------------------------------------------------------------------

func submit(c: Command) -> bool:
	if c.tick < tick or not players.has(c.player_id):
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

func _reject(player: int, what: String, reason: String) -> void:
	events.append({"type": "rejected", "player": player, "what": what, "reason": reason})

## Spielerposition, wenn der Spieler mitspielt und sein Team noch lebt, sonst -1 (mit Ablehnung).
func _active_pos(player: int, what: String) -> int:
	var pos := players.find(player)
	if pos < 0:
		_reject(player, what, "invalid")
		return -1
	if eliminated_teams.has(team_of_pos(pos)):
		_reject(player, what, "eliminated")
		return -1
	return pos

func try_move(player: int, x: int, y: int) -> bool:
	var pos := _active_pos(player, "move")
	if pos < 0:
		return false
	var h := heroes[pos]
	if not h.alive:
		_reject(player, "move", "dead")
		return false
	var dx := map.team_dx(team_of_pos(pos))
	h.mx = clampi(x, dx, dx + map.zone_w)
	h.my = clampi(y, 0, map.zone_h)
	h.moving = h.mx != h.x or h.my != h.y
	return true

func try_learn(player: int, index: int) -> bool:
	var pos := _active_pos(player, "learn")
	if pos < 0:
		return false
	var h := heroes[pos]
	if index < 0 or index >= HeroActor.RANKS:
		_reject(player, "learn", "invalid")
		return false
	var ab: Dictionary = hero_def(pos)["abilities"][index]
	if h.points < 1:
		_reject(player, "learn", "points")
		return false
	if h.ranks[index] >= int(ab["max_rank"]):
		_reject(player, "learn", "max")
		return false
	if h.level < int(ab["req_level"]) + int(ab["req_step"]) * h.ranks[index]:
		_reject(player, "learn", "level")
		return false
	h.ranks[index] += 1
	h.points -= 1
	events.append({"type": "ability_learned", "player": player, "index": index, "rank": h.ranks[index]})
	return true

func try_cast(player: int, index: int, tx: int, ty: int) -> bool:
	var pos := _active_pos(player, "cast")
	if pos < 0:
		return false
	var h := heroes[pos]
	if index < 0 or index >= HeroActor.RANKS:
		_reject(player, "cast", "invalid")
		return false
	if not h.alive:
		_reject(player, "cast", "dead")
		return false
	var ab: Dictionary = hero_def(pos)["abilities"][index]
	var rank: int = h.ranks[index]
	if rank < 1:
		_reject(player, "cast", "rank")
		return false
	if ab["kind"] == "passive":
		_reject(player, "cast", "passive")
		return false
	if h.cds[index] > 0:
		_reject(player, "cast", "cooldown")
		return false
	var cost := HeroMath.rank_val(ab, "mana", rank)
	if h.mana < cost:
		_reject(player, "cast", "mana")
		return false
	if ab["kind"] == "blast" and HeroMath.dist2(h.x, h.y, tx, ty) > int(ab["range"]) * int(ab["range"]):
		_reject(player, "cast", "range")
		return false
	h.mana -= cost
	h.cds[index] = HeroMath.rank_val(ab, "cooldown", rank)
	match ab["kind"]:
		"blast":
			_area_hit(pos, tx, ty, ab, rank)
		"nova":
			_area_hit(pos, h.x, h.y, ab, rank)
		"heal":
			h.hp = mini(hero_max_hp(pos), h.hp + HeroMath.rank_val(ab, "heal", rank))
		"buff":
			h.buff_until = tick + HeroMath.rank_val(ab, "duration", rank)
			h.b_as = HeroMath.rank_val(ab, "attack_speed_pm", rank)
			h.b_dmg = HeroMath.rank_val(ab, "damage_pm", rank)
			h.b_arm = HeroMath.rank_val(ab, "armor", rank)
			h.b_spd = HeroMath.rank_val(ab, "speed_pm", rank)
			h.b_inv = 1 if HeroMath.rank_val(ab, "invuln", rank) > 0 else 0
	events.append({"type": "ability_cast", "player": player, "index": index, "x": tx, "y": ty})
	return true

## Flaechenwirkung (Zielgebiet/Nova) auf alle Einheiten, die das Team des Helden angreifen; Faehigkeitsschaden ignoriert Ruestung.
func _area_hit(pos: int, cx: int, cy: int, ab: Dictionary, rank: int) -> void:
	var t := team_of_pos(pos)
	var r := HeroMath.rank_val(ab, "radius", rank)
	var dmg := HeroMath.rank_val(ab, "damage", rank)
	var stun := HeroMath.rank_val(ab, "stun", rank)
	var slow := HeroMath.rank_val(ab, "slow_pm", rank)
	var slow_t := HeroMath.rank_val(ab, "slow_ticks", rank)
	for u in units:
		if not u.alive or u.team != t or HeroMath.dist2(u.x, u.y, cx, cy) > r * r:
			continue
		if stun > 0:
			u.stun_until = maxi(u.stun_until, tick + stun)
		if slow > 0 and slow_t > 0:
			u.slow_pm = slow
			u.slow_until = maxi(u.slow_until, tick + slow_t)
		if dmg > 0:
			_hit_unit(u, dmg, pos)

func try_send(player: int, unit_id: String, count: int, target: int) -> bool:
	var pos := _active_pos(player, "send")
	if pos < 0:
		return false
	var ti := unit_ids.find(unit_id)
	if ti < 0 or count < 1 or count > int(rules["max_send"]):
		_reject(player, "send", "invalid")
		return false
	var tpos := players.find(target)
	if tpos < 0 or team_of_pos(tpos) == team_of_pos(pos) or eliminated_teams.has(team_of_pos(tpos)):
		_reject(player, "send", "target")
		return false
	if queues[tpos].size() / 2 + count > int(rules["queue_max"]):
		_reject(player, "send", "queue")
		return false
	var d: Dictionary = shop_defs[unit_id]
	var cost: int = int(d["cost"]) * count
	if golds[pos] < cost:
		_reject(player, "send", "gold")
		return false
	golds[pos] -= cost
	income_bonus[pos] += int(d["income"]) * count
	for i in count:
		queues[tpos].append(ti)
		queues[tpos].append(player)
	events.append({"type": "units_sent", "player": player, "unit": unit_id, "count": count, "target": target})
	return true

func try_upgrade(player: int, upgrade_id: String) -> bool:
	var pos := _active_pos(player, "upgrade")
	if pos < 0:
		return false
	var u := upgrade_ids.find(upgrade_id)
	if u < 0:
		_reject(player, "upgrade", "invalid")
		return false
	var d: Dictionary = shop_defs[upgrade_id]
	var lvl: int = upgrades[pos][u]
	if lvl >= d["costs"].size():
		_reject(player, "upgrade", "max")
		return false
	var cost: int = d["costs"][lvl]
	if golds[pos] < cost:
		_reject(player, "upgrade", "gold")
		return false
	golds[pos] -= cost
	upgrades[pos][u] = lvl + 1
	if d["scope"] == "hero" and d["stat"] == "life" and heroes[pos].alive:
		heroes[pos].hp += int(d["per_level"])
	events.append({"type": "upgrade_bought", "player": player, "id": upgrade_id, "level": lvl + 1})
	return true

# --- Simulation ----------------------------------------------------------------------------------

func step() -> void:
	if is_over():
		return
	events.clear()
	fired.clear()
	var cmds: Array = _pending.get(tick, [])
	cmds.sort_custom(HeroWorld._command_order)
	for c in cmds:
		c.apply(self)
	_pending.erase(tick)
	if tick > 0 and tick % int(rules["income_every"]) == 0:
		_pay_income()
	_run_bots()
	_spawn_units()
	for pos in players.size():
		if not eliminated_teams.has(team_of_pos(pos)):
			_step_hero(pos)
	for u in units:
		if u.alive:
			_step_unit(u)
	_compact_units()
	for t in _initial_teams:   # Ausscheiden nach dem Schritt, Reihenfolge nach Team-Index
		if team_lives[t] <= 0 and not eliminated_teams.has(t):
			_eliminate(t)
	tick += 1

func run(ticks: int) -> void:
	for i in ticks:
		step()

## Bots entscheiden reihum alle `HeroBot.THINK_EVERY` Ticks (versetzt nach Position), nach den Commands des Ticks.
func _run_bots() -> void:
	for p in bots:
		var pos := players.find(p)
		if (tick + pos) % HeroBot.THINK_EVERY == 0 and not eliminated_teams.has(team_of_pos(pos)):
			HeroBot.decide(self, pos)

func _pay_income() -> void:
	for pos in players.size():
		if not eliminated_teams.has(team_of_pos(pos)):
			golds[pos] += _income_pos(pos)

func _spawn_units() -> void:
	for pos in players.size():
		if spawn_cd[pos] > 0:
			spawn_cd[pos] -= 1
		if spawn_cd[pos] > 0 or queues[pos].is_empty():
			continue
		var q: Array = queues[pos]
		var ti: int = q[0]
		var sender: int = q[1]
		q.remove_at(1)
		q.remove_at(0)
		spawn_cd[pos] = int(rules["spawn_every"])
		var d: Dictionary = shop_defs[unit_ids[ti]]
		var spos := players.find(sender)
		var u := HeroUnit.new()
		u.id = next_unit_id
		next_unit_id += 1
		u.type_idx = ti
		u.owner = sender
		u.target = players[pos]
		u.team = team_of_pos(pos)
		u.hp_max = int(d["hp"]) * (1000 + _upg_stat(spos, "units", "life_pm")) / 1000
		u.hp = u.hp_max
		u.damage = int(d["damage"]) * (1000 + _upg_stat(spos, "units", "damage_pm")) / 1000
		u.armor = int(d["armor"]) + _upg_stat(spos, "units", "armor")
		_place_unit(u)
		units.append(u)
		events.append({"type": "unit_spawned", "id": u.id, "lane": players[pos]})

func _place_unit(u: HeroUnit) -> void:
	var tpos := players.find(u.target)
	var p := map.point_at(lane_of_pos(tpos), u.d)
	u.x = p.x + map.team_dx(u.team)
	u.y = p.y

func _step_hero(pos: int) -> void:
	var h := heroes[pos]
	for i in HeroActor.RANKS:
		if h.cds[i] > 0:
			h.cds[i] -= 1
	if h.atk_cd > 0:
		h.atk_cd -= 1
	if not h.alive:
		h.respawn_left -= 1
		if h.respawn_left <= 0:
			h.alive = true
			h.hp = hero_max_hp(pos)
			h.mana = hero_max_mana(pos)
			h.x = map.spawn.x + map.team_dx(team_of_pos(pos))
			h.y = map.spawn.y
			h.mx = h.x
			h.my = h.y
			h.moving = false
			h.atk_cd = 0
			events.append({"type": "hero_respawned", "player": players[pos]})
		return
	if h.buff_until != 0 and h.buff_until <= tick:
		h.buff_until = 0
		h.b_as = 0
		h.b_dmg = 0
		h.b_arm = 0
		h.b_spd = 0
		h.b_inv = 0
	if tick % int(rules["hero"]["regen_every"]) == 0:
		h.hp = mini(hero_max_hp(pos), h.hp + int(hero_def(pos)["hp_regen"]) + _passive_sum(pos, "hp_regen"))
		h.mana = mini(hero_max_mana(pos), h.mana + int(hero_def(pos)["mana_regen"]) + _passive_sum(pos, "mana_regen"))
	if h.moving:
		_move_hero(pos)
	elif h.atk_cd == 0:
		_hero_attack(pos)

func _move_hero(pos: int) -> void:
	var h := heroes[pos]
	var sp := hero_speed(pos)
	var dx := h.mx - h.x
	var dy := h.my - h.y
	var d2 := dx * dx + dy * dy
	if d2 <= sp * sp:
		h.x = h.mx
		h.y = h.my
		h.moving = false
		return
	var dist := HeroMath.isqrt(d2)
	h.x += dx * sp / dist
	h.y += dy * sp / dist

func _hero_attack(pos: int) -> void:
	var h := heroes[pos]
	var rg := int(hero_def(pos)["range"])
	var t := team_of_pos(pos)
	var best: HeroUnit = null
	var best_d := rg * rg + 1
	for u in units:
		if u.alive and u.team == t:
			var d2 := HeroMath.dist2(h.x, h.y, u.x, u.y)
			if d2 < best_d:
				best_d = d2
				best = u
	if best == null:
		return
	h.attacks += 1
	var dmg := hero_damage(pos)
	var every := _passive_sum(pos, "crit_every")
	if every > 0 and h.attacks % every == 0:
		dmg = dmg * _passive_sum(pos, "crit_pm") / 1000
	dmg = HeroMath.reduce(dmg, best.armor, int(rules["hero"]["armor_scale"]))
	h.atk_cd = hero_attack_cd(pos)
	var steal := _passive_sum(pos, "lifesteal_pm")
	if steal > 0:
		h.hp = mini(hero_max_hp(pos), h.hp + dmg * steal / 1000)
	fired.append(players[pos])
	_hit_unit(best, dmg, pos)

## Schaden an einer Einheit; bei Tod Kopfgeld und XP an den Helden `pos`.
func _hit_unit(u: HeroUnit, dmg: int, pos: int) -> void:
	u.hp -= dmg
	if u.hp > 0:
		return
	u.hp = 0
	u.alive = false
	var d: Dictionary = shop_defs[unit_ids[u.type_idx]]
	golds[pos] += int(d["bounty"])
	heroes[pos].kills += 1
	_add_xp(pos, int(d["xp"]))
	events.append({"type": "unit_killed", "id": u.id, "player": players[pos]})

func _add_xp(pos: int, amount: int) -> void:
	var h := heroes[pos]
	var maxl := int(rules["hero"]["max_level"])
	if h.level >= maxl:
		return
	h.xp += amount
	while h.level < maxl and h.xp >= int(rules["hero"]["xp"][h.level - 1]):
		h.level += 1
		h.points += 1
		h.hp += int(hero_def(pos)["hp_per_level"])
		h.mana += int(hero_def(pos)["mana_per_level"])
		events.append({"type": "hero_level", "player": players[pos], "level": h.level})

func _damage_hero(pos: int, dmg: int) -> void:
	var h := heroes[pos]
	if not h.alive or hero_invulnerable(pos):
		return
	h.hp -= dmg
	if h.hp > 0:
		return
	h.hp = 0
	h.alive = false
	h.moving = false
	h.respawn_left = int(rules["hero"]["respawn_base"]) + int(rules["hero"]["respawn_per_level"]) * h.level
	h.buff_until = 0
	h.b_as = 0
	h.b_dmg = 0
	h.b_arm = 0
	h.b_spd = 0
	h.b_inv = 0
	events.append({"type": "hero_died", "player": players[pos]})

func _step_unit(u: HeroUnit) -> void:
	var d: Dictionary = shop_defs[unit_ids[u.type_idx]]
	if u.atk_cd > 0:
		u.atk_cd -= 1
	if u.stun_until > tick:
		return
	var rg := int(d["range"])
	var best := -1
	var best_d := rg * rg + 1
	for pos in players.size():
		if _team_of[pos] != u.team:
			continue
		var h := heroes[pos]
		if h.alive and not hero_invulnerable(pos):
			var d2 := HeroMath.dist2(h.x, h.y, u.x, u.y)
			if d2 < best_d:
				best_d = d2
				best = pos
	if best >= 0:
		if u.atk_cd == 0:
			u.atk_cd = int(d["attack_cd"])
			_damage_hero(best, HeroMath.reduce(u.damage, hero_armor(best), int(rules["hero"]["armor_scale"])))
		return
	var sp := int(d["speed"])
	if u.slow_until > tick:
		sp = maxi(1, sp * (1000 - u.slow_pm) / 1000)
	u.d += sp
	var tpos := players.find(u.target)
	if u.d >= map.lane_len[lane_of_pos(tpos)]:
		team_lives[u.team] = maxi(0, team_lives[u.team] - int(d["leak"]))
		u.alive = false
		events.append({"type": "base_hit", "team": u.team, "leak": int(d["leak"]), "lives": team_lives[u.team]})
		return
	_place_unit(u)

func _compact_units() -> void:
	var keep: Array[HeroUnit] = []
	for u in units:
		if u.alive:
			keep.append(u)
	if keep.size() != units.size():
		units = keep

func _eliminate(t: int) -> void:
	eliminated_teams.append(t)
	for u in units:
		if u.team == t:
			u.alive = false
	_compact_units()
	for pos in players.size():
		if team_of_pos(pos) == t:
			queues[pos] = []
		# Absender aus dem ausgeschiedenen Team bleiben in fremden Warteschlangen (schon bezahlt)
	events.append({"type": "team_eliminated", "team": t})

# --- Hash/Snapshot -------------------------------------------------------------------------------

func state_hash() -> int:
	var h := StateHash.new()
	h.add_all([tick, run_seed, players.size(), next_unit_id, _initial_teams])
	h.add_all(players)
	h.add_all(bots)
	h.add_all(bot_rounds)
	h.add_all(golds)
	h.add_all(income_bonus)
	for u in upgrades:
		h.add_all(u)
	h.add_all(team_lives)
	h.add_all(eliminated_teams)
	h.add_all(spawn_cd)
	for q in queues:
		h.add(q.size())
		h.add_all(q)
	for a in heroes:
		h.add_all(a.to_ints())
	h.add(units.size())
	for u in units:
		h.add_all(u.to_ints())
	return h.value()

func to_dict() -> Dictionary:
	var hs := []
	for a in heroes:
		hs.append(a.to_ints())
	var us := []
	for u in units:
		us.append(u.to_ints())
	var qs := []
	for q in queues:
		qs.append(q.duplicate())
	var up := []
	for l in upgrades:
		up.append(l.duplicate())
	return {"seed": run_seed, "tick": tick, "players": players.duplicate(), "golds": golds.duplicate(),
		"income": income_bonus.duplicate(), "upg": up, "lives": team_lives.duplicate(), "elim": eliminated_teams.duplicate(),
		"next_id": next_unit_id, "bots": bots.duplicate(), "bot_rounds": bot_rounds.duplicate(), "heroes": hs, "units": us, "queues": qs, "spawn_cd": spawn_cd.duplicate()}

static func _all_ints(a, n: int, lo: int, hi: int) -> bool:
	if not (a is Array and a.size() == n):
		return false
	for v in a:
		if not (v is int and v >= lo and v <= hi):
			return false
	return true

## Welt aus Snapshot; null bei ungueltigen Daten (nie ein Skriptfehler).
static func _bad(code: int) -> HeroWorld:
	push_warning("Hero-Snapshot abgelehnt (Pruefung %d)" % code)
	return null

static func from_dict(d: Dictionary, p_rules: Dictionary, p_shop: Dictionary) -> HeroWorld:
	for k in ["seed", "tick", "next_id"]:
		if not (d.get(k) is int and d[k] >= 0 and d[k] <= BIG):
			return _bad(1)
	var pl = d.get("players")
	if not (pl is Array and pl.size() >= 1 and pl.size() <= MAX_PLAYERS and _all_ints(pl, pl.size(), 0, 63)):
		return _bad(2)
	for i in range(1, pl.size()):
		if pl[i] <= pl[i - 1]:
			return _bad(3)
	var w := HeroWorld.new(d["seed"])
	if not w.setup(p_rules, p_shop):
		return _bad(4)
	if pl.size() > mini(MAX_PLAYERS, w.team_size * int(p_rules["max_teams"])):
		return _bad(5)
	var bl = d.get("bots")
	if not (bl is Array and bl.size() <= pl.size() and _all_ints(bl, bl.size(), 0, 63)):
		return _bad(22)
	for i in bl.size():
		if not pl.has(bl[i]) or (i > 0 and bl[i] <= bl[i - 1]):
			return _bad(23)
	w._init_players(pl, bl)
	var n: int = pl.size()
	if not _all_ints(d.get("bot_rounds"), n, 0, BIG):
		return _bad(24)
	for i in n:
		w.bot_rounds[i] = d["bot_rounds"][i]
		if d["bot_rounds"][i] != 0 and not bl.has(pl[i]):
			return _bad(25)
	var nt: int = w.team_count()
	if not (_all_ints(d.get("golds"), n, 0, BIG) and _all_ints(d.get("income"), n, 0, BIG) and _all_ints(d.get("spawn_cd"), n, 0, 1000000) \
			and _all_ints(d.get("lives"), nt, 0, int(p_rules["team_lives"]))):
		return _bad(6)
	var el = d.get("elim")
	if not (el is Array and el.size() < nt and _all_ints(el, el.size(), 0, nt - 1)):
		return _bad(7)
	for i in el.size():
		if el.find(el[i]) != i or d["lives"][el[i]] != 0:
			return _bad(8)
	var up = d.get("upg")
	if not (up is Array and up.size() == n):
		return _bad(9)
	for i in n:
		if not _all_ints(up[i], w.upgrade_ids.size(), 0, 100):
			return _bad(10)
		for u in w.upgrade_ids.size():
			if up[i][u] > w.shop_defs[w.upgrade_ids[u]]["costs"].size():
				return _bad(11)
	var hs = d.get("heroes")
	if not (hs is Array and hs.size() == n):
		return _bad(12)
	w.tick = d["tick"]
	w.next_unit_id = d["next_id"]
	w.golds = []
	w.income_bonus = []
	w.spawn_cd = []
	for i in n:
		w.golds.append(d["golds"][i])
		w.income_bonus.append(d["income"][i])
		w.spawn_cd.append(d["spawn_cd"][i])
		for u in w.upgrade_ids.size():
			w.upgrades[i][u] = up[i][u]
	w.team_lives = []
	for t in nt:
		w.team_lives.append(d["lives"][t])
	for t in el:
		w.eliminated_teams.append(t)
	for i in n:
		var a = hs[i]
		if not (_all_ints(a, HeroActor.LEN, -BIG, BIG) and a[0] >= 0 and a[0] < w.hero_ids.size()):
			return _bad(13)
		var h := HeroActor.from_ints(a)
		w.heroes[i] = h
		if not w._hero_valid(i):
			return _bad(14)
	var us = d.get("units")
	if not us is Array:
		return _bad(15)
	w.units.clear()
	var last_id := 0
	for ua in us:
		if not (_all_ints(ua, HeroUnit.LEN, -BIG, BIG) and ua[0] > last_id and ua[0] < w.next_unit_id):
			return _bad(16)
		last_id = ua[0]
		var u := HeroUnit.from_ints(ua)
		var tpos: int = pl.find(u.target)
		if u.type_idx < 0 or u.type_idx >= w.unit_ids.size() or tpos < 0 or not pl.has(u.owner) or u.d < 0 \
				or u.d >= w.map.lane_len[w.lane_of_pos(tpos)] or u.hp < 1 or u.hp > u.hp_max or u.damage < 0 or u.armor < 0 \
				or u.atk_cd < 0 or u.stun_until < 0 or u.slow_until < 0 or u.slow_pm < 0 or u.slow_pm > 1000:
			return _bad(17)
		u.team = w.team_of_pos(tpos)
		if w.eliminated_teams.has(u.team):
			return _bad(18)
		w._place_unit(u)
		w.units.append(u)
	var qs = d.get("queues")
	if not (qs is Array and qs.size() == n):
		return _bad(19)
	for i in n:
		var q = qs[i]
		if not (q is Array and q.size() % 2 == 0 and q.size() / 2 <= int(p_rules["queue_max"])):
			return _bad(20)
		for j in range(0, q.size(), 2):
			if not (q[j] is int and q[j] >= 0 and q[j] < w.unit_ids.size() and q[j + 1] is int and pl.has(q[j + 1])):
				return _bad(21)
		w.queues[i] = q.duplicate()
	return w

## Held `pos` gueltig (Bereiche, Raenge, Ort in der eigenen Zone)? Fuer Snapshots.
func _hero_valid(pos: int) -> bool:
	var h := heroes[pos]
	var dx := map.team_dx(team_of_pos(pos))
	if h.level < 1 or h.level > int(rules["hero"]["max_level"]) or h.xp < 0 or h.points < 0 or h.kills < 0 or h.attacks < 0:
		return false
	if h.x < dx or h.x > dx + map.zone_w or h.y < 0 or h.y > map.zone_h or h.mx < dx or h.mx > dx + map.zone_w or h.my < 0 or h.my > map.zone_h:
		return false
	var abs: Array = hero_def(pos)["abilities"]
	for i in HeroActor.RANKS:
		if h.ranks[i] < 0 or h.ranks[i] > int(abs[i]["max_rank"]) or h.cds[i] < 0:
			return false
	if h.hp < 0 or h.hp > hero_max_hp(pos) or h.mana < 0 or h.mana > hero_max_mana(pos) or h.respawn_left < 0 or h.atk_cd < 0:
		return false
	if h.alive != (h.hp > 0) or h.b_inv < 0 or h.b_inv > 1 or h.buff_until < 0 or h.b_as < 0 or h.b_dmg < 0 or h.b_arm < 0 or h.b_spd < 0:
		return false
	return true
