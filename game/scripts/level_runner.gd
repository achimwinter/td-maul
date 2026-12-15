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
## Die laufende Welt, nur als Basistyp (ADR-0019): Darstellung/HUD eines Modus casten selbst
## (`runner.sim as SimWorld`). Der Runner kennt keine modusspezifischen Klassen.
var sim: SimBase
var speed := 1:                ## 0 = Pause, 1..3 = Geschwindigkeit (im Koop fix 1, ADR-0014)
	set(v):
		speed = 1 if (tick_source != null and tick_source.is_networked()) else v
var tick_source: TickSource    ## Solo oder Lockstep (ADR-0014); der Runner steppt/submittet nie selbst
var local_player := 0
var events: Array[Dictionary] = []   ## Sim-Ereignisse (world.events) seit dem letzten Frame; View konsumiert und leert
var shots: Array[int] = []     ## Turm-ids, die gefeuert haben (View konsumiert und leert)
var step_usec := 0             ## Dauer der Sim-Ticks im letzten Frame (Mikrosekunden; nur Messung/Debug)
var _acc := 0.0
var _rules: Dictionary
var _shop: Dictionary
var _data_mode := ""

## Solo-Spiel. `seed_value` nur lokal gewuerfelt (im Koop kommt der Seed vom Host).
## `rules_override`: oberste Regel-Schluessel, die ueberschrieben werden (z.B. {"start_gold": 600} fuer Dev/Screenshots).
## So laeuft auch der Dev-Pfad ueber Regeldaten statt ueber Schreibzugriffe auf die Welt (ADR-0005).
## `faction`: gewaehlte Fraktion des Solo-Spielers (Paket E; "" oder ungueltig = Standardfraktion, Modi ohne Fraktionen ignorieren es).
## Gibt false zurueck (keine Welt), wenn die Spieldaten ungueltig sind (#6).
func start(seed_value: int, rules_override: Dictionary = {}, faction := "", bot_count := -1, bot_level := "") -> bool:
	if mode == null:
		mode = ModeRegistry.default_mode()
	mode.register_commands()
	if _rules.is_empty() or _data_mode != mode.id:   # Daten gehoeren zum Modus (Runner-Wiederverwendung)
		_rules = mode.load_rules()
		_shop = mode.load_shop()
		_data_mode = mode.id
	var world := mode.create_world(seed_value)
	var nbots := mini(maxi(bot_count if bot_count >= 0 else mode.solo_bots(), 0), mode.solo_bots_max()) if mode.supports_bots() else 0
	var r := _rules.duplicate(true)
	r.merge(mode.solo_rules(nbots), true)
	r.merge(rules_override, true)
	if not world.setup(r, _shop):
		sim = null
		tick_source = null
		return false
	# Solo: ein Spieler (Slot 0), optional Computerspieler (Modi mit Bots, Standard `mode.solo_bots()`)
	var everyone: Array = [0]
	var bots: Array = []
	for i in nbots:
		bots.append(i + 1)
		everyone.append(i + 1)
	world.set_roster(everyone)   # Solo: nur ein Spieler muss "Bereit" druecken
	world.set_bots(bots)
	if bot_level != "" and mode.bot_level_valid(r, bot_level):
		for b in bots:
			world.set_bot_level(b, bot_level)
	var facs := mode.resolve_factions(everyone, {0: faction}, r)
	if not facs.is_empty() and not world.set_factions(everyone, facs):
		sim = null
		tick_source = null
		return false
	sim = world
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
	sim = w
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
	sim = w
	_acc = 0.0
	world_created.emit()

func _process(delta: float) -> void:
	if sim == null or tick_source == null or sim.is_lost():
		return
	_acc += delta * speed
	var steps := 0
	var t0 := Time.get_ticks_usec()
	while _acc >= TICK_DT and steps < MAX_STEPS_PER_FRAME:
		if not tick_source.try_step():
			break                 # Koop: wartet auf Mitspieler (Zeit wird nicht verworfen)
		_acc -= TICK_DT
		_collect_sim_output()
		steps += 1
	step_usec = Time.get_ticks_usec() - t0
	if tick_source.is_networked():
		_acc = minf(_acc, TICK_DT * MAX_STEPS_PER_FRAME)   # Aufhol-Burst begrenzen
	elif steps == MAX_STEPS_PER_FRAME:
		_acc = 0.0                # nur Solo: Rueckstand verwerfen

## Fired/Events der Sim an die View weiterreichen und Ablehnungen melden.
func _collect_sim_output() -> void:
	shots.append_array(sim.fired)
	events.append_array(sim.events)
	for ev in sim.events:
		var rej := mode.rejection_of(ev, local_player)   # Modus entscheidet, was dem Spieler gemeldet wird
		if not rej.is_empty():
			build_rejected.emit(rej["reason"], rej["cell"])

## Solo-Pause (Tempo 0): Bauen/Verkaufen/... wirkt sofort, ohne dass Spielzeit vergeht (ADR-0021). Koop: unveraendert.
func is_frozen_solo() -> bool:
	return speed == 0 and tick_source != null and not tick_source.is_networked()

func send(c: Command) -> void:
	if is_frozen_solo() and sim != null and not sim.is_lost() and tick_source.submit_frozen(c):
		_collect_sim_output()
		return
	tick_source.submit_local(c)
