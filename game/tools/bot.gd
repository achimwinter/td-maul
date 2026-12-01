class_name TdBot
extends RefCounted
## Maze-Bot fuer Tests und Balancing-Laeufe. Spielt ausschliesslich ueber Commands (BuildCommand, KeepCommand,
## CombineCommand, SellCommand) und liest nur oeffentlichen Sim-Zustand. Eigener RandomNumberGenerator (nicht Teil der
## Sim, nur fuer Strategie "random").
##
## Zug-Mechanik (ADR-0018), je Entscheidungsrunde und Spieler eine Aktion, nur in der Bauphase:
## 1. Handkarten platzieren (Maze: naechste Wandkachel des Plans, random: zufaellige Kachel),
## 2. einen Turm der Ziehung behalten (bevorzugt eine Sorte, die der Spieler schon hat => Kombinieren moeglich),
## 3. zwei gleiche behaltene Tuerme kombinieren (die frei werdende Kachel wird spaeter wieder mit einem Stein gefuellt),
## 4. mit Gold Steine kaufen und die Wand weiterbauen.
## Strategie "maze": Serpentinen-Maze. Querwaende (Zeilen im Abstand `row_gap`) mit abwechselnd links/rechts
## offener Luecke, Kachel fuer Kachel in fester Reihenfolge gebaut; Kacheln, die den Weg sperren wuerden
## (Probe via MapDef.path_length_if_blocked), werden uebersprungen.
## "random": zufaellige Kacheln, gelegentlich verkaufen. "idle": tut nichts (Grundlinie).

const DECISION_EVERY := 10   ## Ticks zwischen Entscheidungsrunden (0,5 s)
const STRATEGIES := {
	"maze": {"row_gap": 4, "first_row": 7, "gap_width": 2},
	"random": {},
	"idle": {},
}

var world: SimWorld
var strategy: Dictionary
var strategy_name: String
var rng := RandomNumberGenerator.new()
var seq := 0
var spent := 0
var builds := 0
var _round := 0
var _plan: Array[Vector2i] = []   ## Baureihenfolge der Maze-Waende
var _plan_next := 0
var _tower_k := 0
var _claimed := {}                ## in dieser Runde schon vergebene Turmkacheln
var _refill: Array[Vector2i] = [] ## durch Kombinieren frei gewordene Kacheln (wieder zumauern)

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
	return world.rules["draw"]["stone"]

## Eine Entscheidungsrunde: jeder Spieler fuehrt hoechstens eine Aktion aus (nur in der Bauphase).
func decide() -> void:
	if strategy_name == "idle" or not world.in_build_phase():
		return
	_round += 1
	_claimed.clear()
	for p in world.golds.size():
		_act(p)

func _act(p: int) -> void:
	if not world.hands[p].is_empty():
		var c := _pick_tower_cell()
		if c.x >= 0:
			world.submit(BuildCommand.make(p, world.tick, _next_seq(), world.hands[p][0], c))
			builds += 1
			return
	if not world.drawn[p].is_empty():
		var keep := _best_to_keep(p)
		if keep.x >= 0:
			world.submit(KeepCommand.make(p, world.tick, _next_seq(), keep))
			return
	var pair := _find_pair(p)
	if pair.size() == 2:
		world.submit(CombineCommand.make(p, world.tick, _next_seq(), pair[0], pair[1]))
		_refill.append(pair[1])
		return
	var cost := world.price_of(stone_id())
	if world.gold_of(p) >= cost:
		var cell := _pick_refill() if not _refill.is_empty() else _pick_cell()
		if cell.x < 0:
			return
		if strategy_name == "random" and rng.randi() % 8 == 0:
			world.submit(SellCommand.make(p, world.tick, _next_seq(), _pick_cell_random()))
		world.submit(BuildCommand.make(p, world.tick, _next_seq(), stone_id(), cell))
		spent += cost
		builds += 1

## Turmkachel: Maze-Bot neben dem aktuellen Gegnerweg (dort schiessen Tuerme), Random-Bot zufaellig.
func _pick_tower_cell() -> Vector2i:
	if strategy_name == "random":
		return _pick_cell_random()
	var path := world.map.path_cells()
	for i in 40:
		var c: Vector2i = path[(_tower_k * 11 + 5) % path.size()]
		_tower_k += 1
		for d in Pathing.DIRS:
			var n := c + d
			if world.can_build_at(n) and not _claimed.has(n) and world.map.path_length_if_blocked(n) >= 0:
				_claimed[n] = true
				return n
	return Vector2i(-1, -1)

func _pick_cell() -> Vector2i:
	return _pick_cell_random() if strategy_name == "random" else _pick_cell_maze()

## Turm der Ziehung, dessen Definition der Spieler schon als behaltenen Turm besitzt (sonst der erste).
func _best_to_keep(p: int) -> Vector2i:
	var have := {}
	for b in world.buildings:
		if b.alive and b.owner_id == p and not world.drawn[p].has(b.id):
			have[b.def_id] = int(have.get(b.def_id, 0)) + 1
	var has_air := false   # Luftziel-Turm vorhanden? Sonst bevorzugt behalten (Flieger-Wellen)
	for b in world.buildings:
		if b.alive and b.owner_id == p and not world.drawn[p].has(b.id) and (b as Tower).targets == "both":
			has_air = true
	var best := Vector2i(-1, -1)
	var best_n := -1
	for id in world.drawn[p]:
		var b := world.get_entity(id) as Building
		if b != null and b.alive:
			var n: int = have.get(b.def_id, 0)
			if not has_air and (b as Tower).targets == "both":
				n += 100
			if n > best_n:
				best_n = n
				best = b.cell
	return best

## Zwei behaltene eigene Tuerme gleicher Definition mit moeglicher naechster Stufe (kleinste ids zuerst).
func _find_pair(p: int) -> Array[Vector2i]:
	var first := {}
	for b in world.buildings:
		if not b.alive or b.owner_id != p or world.drawn[p].has(b.id) or world.next_tier_id(b.def_id) == "":
			continue
		if first.has(b.def_id):
			return [first[b.def_id], b.cell]
		first[b.def_id] = b.cell
	return []

func _pick_refill() -> Vector2i:
	while not _refill.is_empty():
		var c: Vector2i = _refill[0]
		if world.map.is_buildable(c) and world.map.path_length_if_blocked(c) >= 0:
			return c
		_refill.remove_at(0)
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
	while w.tick < max_ticks and not w.is_over():
		if w.tick % DECISION_EVERY == 0:
			bot.decide()
		w.step()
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
		"hash": w.state_hash(),
	}
