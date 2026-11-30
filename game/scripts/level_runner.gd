class_name LevelRunner
extends Node
## Treibt die Simulation mit festem Takt (20 Hz) und nimmt Spieleraktionen als Commands an.
## Die Sim läuft unabhängig von der Framerate (ADR-0004/0005). Commands werden mit Input-Delay
## für einen künftigen Tick eingeplant (im Koop identisch auf allen Peers).

signal world_created

const TICK_DT := 1.0 / SimWorld.TICKS_PER_SECOND
const MAX_STEPS_PER_FRAME := 8

var world: SimWorld
var speed := 1                 ## 0 = Pause, 1..3 = Geschwindigkeit
var input_delay := 2           ## Ticks
var local_player := 0
var shots: Array[int] = []     ## Turm-ids, die gefeuert haben (View konsumiert und leert)
var _acc := 0.0
var _seq := 0
var _rules: Dictionary
var _shop: Dictionary

func start(seed_value: int) -> void:
	if _rules.is_empty():
		_rules = Registry.load_json("res://data/rules.json")
		_shop = Registry.load_dir("res://data/shop")
	world = SimWorld.new(seed_value)
	world.setup(_rules.duplicate(true), _shop)
	_acc = 0.0
	_seq = 0
	shots.clear()
	world_created.emit()

func _process(delta: float) -> void:
	if world == null or world.is_lost():
		return
	_acc += delta * speed
	var steps := 0
	while _acc >= TICK_DT and steps < MAX_STEPS_PER_FRAME:
		_acc -= TICK_DT
		world.step()
		shots.append_array(world.fired)
		steps += 1
	if steps == MAX_STEPS_PER_FRAME:
		_acc = 0.0

func send(c: Command) -> void:
	c.player_id = local_player
	c.tick = world.tick + input_delay
	c.seq = _seq
	_seq += 1
	world.submit(c)

func buy(item_id: String, cell: Vector2i) -> void:
	send(BuyCommand.make(local_player, 0, 0, item_id, cell))

func upgrade(building_id: int, stat: String) -> void:
	send(UpgradeCommand.make(local_player, 0, 0, building_id, stat))

func choose(index: int) -> void:
	send(ChooseLevelUpCommand.make(local_player, 0, 0, index))
