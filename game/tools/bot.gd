class_name TdBot
extends RefCounted
## Maze-Bot fuer Tests und Balancing-Laeufe. Spielt ausschliesslich ueber Commands (BuildCommand,
## SellCommand) und liest nur oeffentlichen Sim-Zustand. Eigener RandomNumberGenerator (nicht Teil der Sim,
## nur fuer Strategie "random").
##
## Strategie "maze": Serpentinen-Maze. Querwaende (Zeilen im Abstand `row_gap`) mit abwechselnd links/rechts
## offener Luecke, Kachel fuer Kachel in fester Reihenfolge gebaut; Kacheln, die den Weg sperren wuerden
## (Probe via MapDef.path_length_if_blocked), werden uebersprungen. Abwechselnd Einzel-/Flaechenturm.
## "random": zufaellige Kacheln, gelegentlich verkaufen. "idle": tut nichts (Grundlinie).

const DECISION_EVERY := 10   ## Ticks zwischen Entscheidungsrunden (0,5 s)
const STRATEGIES := {
	"maze": {"row_gap": 4, "first_row": 7, "gap_width": 2, "area_every": 3},
	"random": {"area_every": 2},
	"idle": {"area_every": 1},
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

func _init(p_world: SimWorld, p_strategy: String, bot_seed: int, overrides: Dictionary = {}) -> void:
	world = p_world
	strategy_name = p_strategy
	strategy = STRATEGIES[p_strategy].duplicate(true)
	for k in overrides:
		strategy[k] = overrides[k]
	rng.seed = bot_seed
	if strategy_name == "maze":
		_make_plan()

func _items() -> Array[String]:
	var ids: Array[String] = []
	for id in world.shop_order():
		ids.append(id)
	return ids

## Eine Entscheidungsrunde: jeder Spieler baut hoechstens einen Turm.
func decide() -> void:
	if strategy_name == "idle":
		return
	_round += 1
	for p in world.golds.size():
		var item := _pick_item(p)
		if world.gold_of(p) < world.price_of(item):
			continue
		var cell := _pick_cell_random() if strategy_name == "random" else _pick_cell_maze()
		if cell.x < 0:
			continue
		if strategy_name == "random" and rng.randi() % 8 == 0:
			var sc := _pick_cell_random()
			world.submit(SellCommand.make(p, world.tick, _next_seq(), sc))
		world.submit(BuildCommand.make(p, world.tick, _next_seq(), item, cell))
		spent += world.price_of(item)
		builds += 1

func _next_seq() -> int:
	seq += 1
	return seq

func _pick_item(p: int) -> String:
	var items := _items()
	var every: int = strategy["area_every"]
	return items[1 if every > 0 and (builds + p) % every == every - 1 and items.size() > 1 else 0]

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
		return c
	return Vector2i(-1, -1)

## Komplettes Spiel (headless). Liefert eine Ergebniszeile fuer Auswertung/Tests.
static func play(rules: Dictionary, shop: Dictionary, run_seed: int, strategy_name: String, max_ticks: int, overrides: Dictionary = {}) -> Dictionary:
	var w := SimWorld.new(run_seed)
	w.setup(rules, shop)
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
		"strategy": strategy_name, "seed": run_seed, "wave": w.wave_number(), "kills": w.kills, "ticks": w.tick,
		"capped": not w.is_over(), "won": w.is_won(), "lost": w.is_lost(), "lives": w.lives, "towers": towers,
		"gold": w.golds.duplicate(), "spent": bot.spent, "path_len": w.map.path_length(), "first_leak": first_leak,
		"hash": w.state_hash(),
	}
