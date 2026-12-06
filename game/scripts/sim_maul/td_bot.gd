class_name TdBot
extends RefCounted
## Maze-Bot fuer Tests und Balancing-Laeufe. Spielt ausschliesslich ueber Commands (BuildCommand, UpgradeCommand,
## SellCommand) und liest nur oeffentlichen Sim-Zustand. Eigener RandomNumberGenerator (nicht Teil der Sim, nur fuer
## Strategie "random").
##
## Kaufmodell (ADR-0021), je Entscheidungsrunde und Spieler hoechstens eine Aktion, nur in der Bauphase:
## 1. Fehlt ein Turm mit Luftziel und kommen bald Flieger, wird einer gekauft.
## 2. Steine (Wand des Mazes) und Tuerme teilen sich das Gold: Steine bis zu einem Anteil der Turmausgaben.
## 3. Neue Tuerme kommen neben den Gegnerweg (reihum durch den Kaufpool der Fraktion); sind genug Tuerme da
##    (`towers_base` + Welle), werden stattdessen Tuerme verbessert (niedrigste Stufe zuerst).
## Strategie "maze": Serpentinen-Maze. Querwaende (Zeilen im Abstand `row_gap`) mit abwechselnd links/rechts
## offener Luecke, Kachel fuer Kachel in fester Reihenfolge gebaut; Kacheln, die den Weg sperren wuerden
## (Probe via MapDef.path_length_if_blocked), werden uebersprungen.
## "random": zufaellige Aktionen (kaufen, bauen, verbessern, verkaufen) auf zufaelligen Kacheln. "idle": tut nichts.

const DECISION_EVERY := 10   ## Ticks zwischen Entscheidungsrunden (0,5 s)
const STRATEGIES := {
	"maze": {"row_gap": 4, "first_row": 7, "gap_width": 2, "towers_base": 4, "towers_min": 3, "stone_share_permille": 400},
	"random": {},
	"idle": {},
}

var world: SimWorld
var strategy: Dictionary
var strategy_name: String
var rng := RandomNumberGenerator.new()
var seq := 0
var spent := 0            ## insgesamt ausgegebenes Gold (Kauf + Upgrade)
var spent_stone := 0      ## davon Steine
var spent_tower := 0      ## davon Tuerme und Upgrades
var builds := 0
var _plan: Array[Vector2i] = []   ## Baureihenfolge der Maze-Waende
var _plan_next := 0
var _tower_k := 0
var _buy_k := 0
var _claimed := {}                ## in dieser Runde schon vergebene Turmkacheln

func _init(p_world: SimWorld, p_strategy: String, bot_seed: int, overrides: Dictionary = {}) -> void:
	world = p_world
	strategy_name = p_strategy
	strategy = STRATEGIES[p_strategy].duplicate(true)
	for k in overrides:
		strategy[k] = overrides[k]
	rng.seed = bot_seed
	if strategy_name == "maze":
		_make_plan()

## Id des Steins (kaufbarer Wegblocker).
func stone_id() -> String:
	return world.rules["shop"]["stone"]

## Eine Entscheidungsrunde: jeder Spieler fuehrt hoechstens eine Aktion aus (nur in der Bauphase).
func decide() -> void:
	if strategy_name == "idle" or not world.in_build_phase():
		return
	_claimed.clear()
	for p in world.golds.size():
		if strategy_name == "random":
			_act_random(p)
		else:
			_act_maze(p)

## Eine Entscheidungsrunde nur fuer Spieler `p` (Versus: ein Bot je Board, die anderen Slots bleiben unberuehrt).
func decide_player(p: int) -> void:
	if strategy_name == "idle" or not world.in_build_phase():
		return
	_claimed.clear()
	if strategy_name == "random":
		_act_random(p)
	else:
		_act_maze(p)

## Bot-Zustand fuer den Snapshot (Resync): alles, was kuenftige Entscheidungen beeinflusst (nur "maze", ohne Zufall).
func state_ints() -> Array[int]:
	return [seq, spent, spent_stone, spent_tower, builds, _plan_next, _tower_k, _buy_k]

func load_state_ints(a: Array) -> void:
	seq = a[0]; spent = a[1]; spent_stone = a[2]; spent_tower = a[3]; builds = a[4]
	_plan_next = a[5]; _tower_k = a[6]; _buy_k = a[7]

func _my_towers(p: int) -> Array[Building]:
	var out: Array[Building] = []
	for b in world.buildings:
		if b.alive and b.owner_id == p and (b as Tower).mode != "stone":
			out.append(b)
	return out

func _has_air(p: int) -> bool:
	for b in _my_towers(p):
		if (b as Tower).targets == "both":
			return true
	return false

func _act_maze(p: int) -> void:
	var gold := world.gold_of(p)
	var pool: Array = world.pool_of(p)
	var wave := world.wave_number()
	var towers := _my_towers(p)
	# 1. Luftabwehr vor der ersten Flieger-Welle
	var air_every := int(world.rules["wave"].get("air_every", 0))
	if air_every > 0 and not _has_air(p) and wave >= air_every - 2:
		for id in pool:
			if world.shop_defs[id].get("targets", "ground") == "both":
				_buy_tower(p, id)
				return
	# 2. Wand (Steine) mit einem Anteil des Goldes
	var share: int = strategy["stone_share_permille"]
	if towers.size() >= int(strategy["towers_min"]) and spent_stone * 1000 <= spent_tower * share + 40000 and _plan_next < _plan.size():
		if gold >= world.price_of(stone_id()):
			var c := _pick_cell_maze()
			if c.x >= 0:
				_buy(p, stone_id(), c)
		return
	# 3. Tuerme kaufen oder verbessern (die ersten `towers_min` Tuerme vor jeder Wand)
	if towers.size() < int(strategy["towers_base"]) + wave:
		var id: String = pool[_buy_k % pool.size()]
		if gold >= world.price_of(id):
			_buy_tower(p, id)
		return
	var best: Building = null
	for b in towers:
		if not world.upgrade_paths(b.def_id).is_empty() and world.upgrade_unmet(b.cell, _pick_path(b)).is_empty() \
				and (best == null or (b as Tower).tier < (best as Tower).tier):
			best = b
	if best != null and gold >= world.upgrade_cost(best.cell, _pick_path(best)):
		_upgrade(p, best.cell)
	elif best == null and gold >= world.price_of(pool[0]):
		_buy_tower(p, pool[_buy_k % pool.size()])

func _act_random(p: int) -> void:
	var pool: Array = world.pool_of(p)
	match rng.randi() % 10:
		0:
			world.submit(SellCommand.make(p, world.tick, _next_seq(), _pick_cell_random()))
		1, 2:
			var b := _random_tower(p)
			if b != null:
				_upgrade(p, b.cell)
		3, 4:
			_buy(p, stone_id(), _pick_cell_random())
		_:
			_buy(p, pool[rng.randi() % pool.size()], _pick_cell_random())

func _random_tower(p: int) -> Building:
	var own: Array[Building] = []
	for b in world.buildings:
		if b.alive and b.owner_id == p:
			own.append(b)
	return own[rng.randi() % own.size()] if not own.is_empty() else null

func _buy_tower(p: int, id: String) -> void:
	var c := _pick_tower_cell(p)
	_buy_k += 1
	if c.x >= 0 and world.gold_of(p) >= world.price_of(id):
		_buy(p, id, c)

func _buy(p: int, id: String, cell: Vector2i) -> void:
	var cost := world.price_of(id)
	if world.gold_of(p) < cost:
		return
	world.submit(BuildCommand.make(p, world.tick, _next_seq(), id, cell))
	spent += cost
	if id == stone_id():
		spent_stone += cost
	else:
		spent_tower += cost
	builds += 1

## Pfadwahl des Bots: bei der Verzweigung abwechselnd nach Turm-id (deterministisch, beide Pfade werden gemessen).
func _pick_path(b: Building) -> String:
	var paths := world.upgrade_paths(b.def_id)
	if paths.is_empty():
		return ""
	return paths[b.id % paths.size()]

func _upgrade(p: int, cell: Vector2i) -> void:
	var b := world.building_at(cell)
	if b == null:
		return
	var path := _pick_path(b)
	var cost := world.upgrade_cost(cell, path)
	if cost < 0 or world.gold_of(p) < cost or not world.upgrade_unmet(cell, path).is_empty():   # gesperrte Meisterstufen ueberspringen
		return
	world.submit(UpgradeCommand.make(p, world.tick, _next_seq(), cell, path))
	spent += cost
	spent_tower += cost

## Turmkachel: Maze-Bot neben dem aktuellen Gegnerweg (dort schiessen Tuerme), Random-Bot zufaellig.
func _pick_tower_cell(p := -1) -> Vector2i:
	var path := world.map.path_cells()
	for i in 40:
		var c: Vector2i = path[(_tower_k * 11 + 5) % path.size()]
		_tower_k += 1
		for d in Pathing.DIRS:
			var n := c + d
			if world.can_build_at(n) and (p < 0 or world.area_ok(p, n)) and not _claimed.has(n) and world.map.path_length_if_blocked(n) >= 0:
				_claimed[n] = true
				return n
	return Vector2i(-1, -1)

func _next_seq() -> int:
	seq += 1
	return seq

func _pick_cell_random() -> Vector2i:
	return Vector2i(rng.randi_range(0, world.map.width - 1), rng.randi_range(0, world.map.height - 1))

func _make_plan() -> void:
	var m := world.map
	var gap: int = strategy["gap_width"]
	var k := 0
	var y: int = strategy["first_row"]
	while y < m.height - 2:
		var x0 := 0 if k % 2 == 0 else gap
		var x1 := m.width - 1 - gap if k % 2 == 0 else m.width - 1
		for x in range(x0, x1 + 1):
			_plan.append(Vector2i(x, y))
		y += strategy["row_gap"]
		k += 1

func _pick_cell_maze() -> Vector2i:
	while _plan_next < _plan.size():
		var c := _plan[_plan_next]
		if world.map.is_zone(c) or world.map.is_solid(c):
			_plan_next += 1
			continue
		if world.map.path_length_if_blocked(c) < 0:
			_plan_next += 1   # wuerde den Weg sperren: dauerhaft auslassen
			continue
		_plan_next += 1   # beansprucht (mehrere Spieler pro Runde bekommen verschiedene Kacheln)
		return c
	return Vector2i(-1, -1)

## Komplettes Spiel (headless). Liefert eine Ergebniszeile fuer Auswertung/Tests.
## `faction` ("" = neutraler Pool): alle Slots spielen diese Fraktion (Paket E).
static func play(rules: Dictionary, shop: Dictionary, run_seed: int, strategy_name: String, max_ticks: int, overrides: Dictionary = {}, faction := "") -> Dictionary:
	var w := SimWorld.new(run_seed)
	w.setup(rules, shop)
	if faction != "":
		var ids: Array = range(w.golds.size())
		var facs: Array = []
		facs.resize(ids.size())
		facs.fill(faction)
		w.set_factions(ids, facs)
	var bot := TdBot.new(w, strategy_name, run_seed * 31 + 7, overrides)
	var first_leak := -1
	var start_lives := w.lives
	var wave_gold: Array[int] = []   ## mittlerer Gold-Bestand der Slots beim Start jeder Welle (ungenutztes Gold)
	var air_waves := 0
	var air_leaks := 0               ## in Flieger-Wellen verlorene Leben
	var prev_lives := w.lives
	var cur_air := false
	while w.tick < max_ticks and not w.is_over():
		if w.tick % DECISION_EVERY == 0:
			bot.decide()
		w.step()
		for ev in w.events:
			if ev["type"] == "wave_started":
				var sum := 0
				for g in w.golds:
					sum += g
				wave_gold.append(sum / maxi(w.golds.size(), 1))
				cur_air = bool(w.rules["enemy_types"][w.director.type_for_wave(int(ev["wave"]) - 1)].get("flying", false))
				air_waves += 1 if cur_air else 0
		if w.lives < prev_lives and cur_air:
			air_leaks += prev_lives - w.lives
		prev_lives = w.lives
		if first_leak < 0 and w.lives < start_lives:
			first_leak = w.wave_number()
	var towers := 0
	for b in w.buildings:
		if b.alive:
			towers += 1
	return {
		"strategy": strategy_name, "faction": faction, "seed": run_seed, "wave": w.wave_number(), "kills": w.kills, "ticks": w.tick,
		"capped": not w.is_over(), "won": w.is_won(), "lost": w.is_lost(), "lives": w.lives, "towers": towers,
		"gold": w.golds.duplicate(), "spent": bot.spent, "path_len": w.map.path_length(), "first_leak": first_leak,
		"gold_med": _median_int(wave_gold), "gold_late": _median_int(wave_gold.slice(wave_gold.size() * 2 / 3)),
		"air_waves": air_waves, "air_leaks": air_leaks, "spent_stone": bot.spent_stone, "spent_tower": bot.spent_tower,
		"hash": w.state_hash(),
	}

static func _median_int(a: Array) -> int:
	if a.is_empty():
		return 0
	var b := a.duplicate()
	b.sort()
	return b[b.size() / 2]
