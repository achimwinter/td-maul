class_name LevelRunner
extends Node
## Treibt die Simulation mit festem Takt (20 Hz) und nimmt Spieleraktionen als Commands an.
## Die Sim läuft unabhängig von der Framerate (ADR-0004/0005). Commands werden mit Input-Delay
## für einen künftigen Tick eingeplant (im Koop identisch auf allen Peers).

signal world_created
signal build_rejected(reason: String, cell: Vector2i)   ## eigener Bauversuch wurde von der Sim abgelehnt (Anzeige)

const TICK_DT := 1.0 / SimBase.TICKS_PER_SECOND
const MAX_STEPS_PER_FRAME := 8

var mode: GameMode             ## Spielmodus (ADR-0019); Standard: ModeRegistry.default_mode()
## Welt in Maul-Typ (Darstellung/HUD des Maul-Modus greifen typisiert darauf zu). Fuer andere Modi
## ist sie null; Modus-neutraler Zugriff ueber `sim` (SimBase). Rogue-Darstellung castet `sim` selbst.
var world: SimWorld
var sim: SimBase:
	get: return world
var speed := 1:                ## 0 = Pause, 1..3 = Geschwindigkeit (im Koop fix 1, ADR-0014)
	set(v):
		speed = 1 if (tick_source != null and tick_source.is_networked()) else v
var tick_source: TickSource    ## Solo oder Lockstep (ADR-0014); der Runner steppt/submittet nie selbst
var local_player := 0
var events: Array[Dictionary] = []   ## Sim-Ereignisse (world.events) seit dem letzten Frame; View konsumiert und leert
var shots: Array[int] = []     ## Turm-ids, die gefeuert haben (View konsumiert und leert)
var _acc := 0.0
var _rules: Dictionary
var _shop: Dictionary

## Solo-Spiel. `seed_value` nur lokal gewuerfelt (im Koop kommt der Seed vom Host).
## `rules_override`: oberste Regel-Schluessel, die ueberschrieben werden (z.B. {"start_gold": 600} fuer Dev/Screenshots).
## So laeuft auch der Dev-Pfad ueber Regeldaten statt ueber Schreibzugriffe auf die Welt (ADR-0005).
## Gibt false zurueck (keine Welt), wenn die Spieldaten ungueltig sind (#6).
func start(seed_value: int, rules_override: Dictionary = {}) -> bool:
	if mode == null:
		mode = ModeRegistry.default_mode()
	mode.register_commands()
	if _rules.is_empty():
		_rules = mode.load_rules()
		_shop = mode.load_shop()
	world = mode.create_world(seed_value) as SimWorld
	var r := _rules.duplicate(true)
	r.merge(rules_override, true)
	if not world.setup(r, _shop):
		world = null
		tick_source = null
		return false
	world.set_roster([0])   # Solo: nur ein Spieler muss "Bereit" druecken
	_detach_session()
	tick_source = SoloTickSource.new()
	tick_source.world = world
	local_player = 0
	_after_start()
	speed = 1
	return true

## Koop-Spiel: Welt wurde aus dem Start-Handshake gebaut (LockstepSession.build_world).
func start_coop(session: LockstepSession, w: SimBase) -> void:
	_detach_session()
	mode = session.mode
	world = w as SimWorld
	tick_source = session
	local_player = session.local_player()
	session.world_replaced.connect(_on_world_replaced)
	session.attach_world(w)
	_after_start()
	speed = 1

func _after_start() -> void:
	_acc = 0.0
	shots.clear()
	events.clear()
	world_created.emit()

func _detach_session() -> void:
	var ls := tick_source as LockstepSession
	if ls != null and ls.world_replaced.is_connected(_on_world_replaced):
		ls.world_replaced.disconnect(_on_world_replaced)

func _on_world_replaced(w: SimBase) -> void:
	world = w as SimWorld
	_acc = 0.0
	world_created.emit()

func _process(delta: float) -> void:
	if world == null or tick_source == null or world.is_lost():
		return
	_acc += delta * speed
	var steps := 0
	while _acc >= TICK_DT and steps < MAX_STEPS_PER_FRAME:
		if not tick_source.try_step():
			break                 # Koop: wartet auf Mitspieler (Zeit wird nicht verworfen)
		_acc -= TICK_DT
		shots.append_array(world.fired)
		events.append_array(world.events)
		for ev in world.events:
			if ev["type"] == "build_rejected" and ev["player"] == local_player:
				build_rejected.emit(ev["reason"], ev["cell"])
			elif ev["type"] in ["sell_rejected", "keep_rejected", "combine_rejected"] and ev["player"] == local_player \
					and ev["reason"] in ["phase", "budget", "pending", "mismatch", "max"]:
				build_rejected.emit(ev["reason"], ev["cell"])
		steps += 1
	if tick_source.is_networked():
		_acc = minf(_acc, TICK_DT * MAX_STEPS_PER_FRAME)   # Aufhol-Burst begrenzen
	elif steps == MAX_STEPS_PER_FRAME:
		_acc = 0.0                # nur Solo: Rueckstand verwerfen

func send(c: Command) -> void:
	tick_source.submit_local(c)

func build(item_id: String, cell: Vector2i) -> void:
	send(BuildCommand.make(local_player, 0, 0, item_id, cell))

func sell(cell: Vector2i) -> void:
	send(SellCommand.make(local_player, 0, 0, cell))

func keep(cell: Vector2i) -> void:
	send(KeepCommand.make(local_player, 0, 0, cell))

func combine(cell: Vector2i, other: Vector2i) -> void:
	send(CombineCommand.make(local_player, 0, 0, cell, other))

func ready(value := true) -> void:
	send(ReadyCommand.make(local_player, 0, 0, value))
