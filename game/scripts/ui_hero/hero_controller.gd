class_name HeroController
extends ModeController
## Darstellung und Eingabe des Hero-Modus (ADR-0026): Welt-Ansicht (`HeroView`), HUD (`HeroHud`), Heldensteuerung per
## Maus/Touch/Tasten (Logik in `HeroInputModel`) und im Solo die Computergegner (`HeroSoloBot`, sendet Commands an die Sim).
## Haelt keinen Spielzustand ausser der scharf gestellten Faehigkeit (Eingabezustand).

var view: HeroView
var hud: HeroHud
var bot := HeroSoloBot.new()
var armed := -1                 ## Zielfaehigkeit wartet auf den naechsten Klick (-1 keine)
var _runner: LevelRunner
var _cam: CameraRig
var _fit_all := false

func setup(p_runner: Node, p_cam: Node) -> void:
	super.setup(p_runner, p_cam)
	_runner = p_runner as LevelRunner
	_cam = p_cam as CameraRig
	view = HeroView.new()
	add_child(view)
	hud = HeroHud.new()
	add_child(hud)
	hud.setup(_runner)
	view.setup(_runner)
	hud.restart_requested.connect(func(): restart_requested.emit())
	hud.menu_requested.connect(func(): menu_requested.emit())
	hud.ability_pressed.connect(_on_ability)
	hud.learn_pressed.connect(_on_learn)
	_runner.world_created.connect(_on_world_created)

func create_help(layer: int) -> OverlayPanel:
	return HeroHelpPanel.new(layer)

func set_game_visible(v: bool) -> void:
	hud.visible = v
	view.visible = v

func _on_world_created() -> void:
	armed = -1
	bot = HeroSoloBot.new()

func enter_game() -> void:
	set_game_visible(true)
	armed = -1
	_fit_all = false
	_cam.bounds = view.map_rect().grow(400.0)
	_fit()

func _fit() -> void:
	var w := _runner.sim as HeroWorld
	var rect := view.map_rect() if _fit_all else view.zone_rect(maxi(w.team_of(_runner.local_player), 0))
	_cam.fit(rect, 80.0, HeroHud.BOTTOM_H + 20.0)

func update_frame() -> void:
	var w := _runner.sim as HeroWorld
	if w == null:
		return
	view.armed = armed
	hud.armed = armed
	view.mouse_world = Vector2i(-1, -1) if hud.is_mouse_over_ui() else HeroView.to_world(view.get_global_mouse_position())
	_run_bots(w)

## Solo: die anderen Spieler spielt `HeroSoloBot` (Commands direkt an die Sim, nie im Netz).
func _run_bots(w: HeroWorld) -> void:
	if _runner.tick_source == null or _runner.tick_source.is_networked() or w.is_over():
		return
	for p in w.players:
		if p != _runner.local_player:
			for c in bot.think(w, p):
				w.submit(c)

func is_mouse_over_ui() -> bool:
	return hud.is_mouse_over_ui()

func cancel_selection() -> bool:
	if armed >= 0:
		armed = -1
		return true
	return false

func _running(w: HeroWorld) -> bool:
	return w != null and HeroHudModel.over_state(w, _runner.local_player) == ""

func handle_input(event: InputEvent) -> void:
	var w := _runner.sim as HeroWorld
	if not _running(w):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		match key:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4:
				var i := (key - KEY_1) if key <= KEY_4 else (key - KEY_KP_1)
				if (event as InputEventKey).shift_pressed:
					_on_learn(i)
				else:
					_on_ability(i)
			KEY_B:
				hud.toggle_side()
			KEY_H:
				_focus_hero(w)
			KEY_F:
				_fit_all = not _fit_all
				_fit()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var touch := mb.device == InputEvent.DEVICE_ID_EMULATION
		if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			_world_click(w, true)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if touch and not mb.pressed and not _cam.touch_moved:
				_world_click(w, false)
			elif not touch and mb.pressed:
				_world_click(w, false)

func _focus_hero(w: HeroWorld) -> void:
	var h := w.hero_of(_runner.local_player)
	if h != null:
		_cam.position = Vector2(HeroView.px(h.x), HeroView.px(h.y))

func _world_click(w: HeroWorld, right: bool) -> void:
	var wp := HeroView.to_world(view.get_global_mouse_position())
	_apply(HeroInputModel.world_click(w, _runner.local_player, armed, wp.x, wp.y, right))

func _on_ability(index: int) -> void:
	var w := _runner.sim as HeroWorld
	if _running(w):
		_apply(HeroInputModel.ability_press(w, _runner.local_player, index, armed))

func _on_learn(index: int) -> void:
	var w := _runner.sim as HeroWorld
	if _running(w):
		_apply(HeroInputModel.learn_press(w, _runner.local_player, index))

## Ergebnis des Eingabemodells ausfuehren (Command senden / Zielmodus wechseln / Meldung zeigen).
func _apply(res: Dictionary) -> void:
	match res["action"]:
		"cast":
			HeroActions.cast(_runner, res["index"], res.get("x", 0), res.get("y", 0))
			armed = -1
		"arm":
			armed = res["index"]
		"disarm":
			armed = -1
		"move":
			HeroActions.move(_runner, res["x"], res["y"])
		"learn":
			HeroActions.learn(_runner, res["index"])
	if res.get("toast", "") != "":
		hud.toast(res["toast"])

## Dev: Autoplay (Einheiten senden, Fertigkeiten, Held bewegen und zaubern), Screenshot nach kurzer Laufzeit.
func dev_screenshot(path: String) -> void:
	var w := _runner.sim as HeroWorld
	var local := _runner.local_player
	var ts := HeroHudModel.targets(w, local)
	for k in 6:
		HeroActions.send_units(_runner, ["soldier", "archer", "knight", "mage", "soldier", "wyvern"][k], 1, ts[k % ts.size()])
	HeroActions.upgrade(_runner, "up_unit_life")
	HeroActions.learn(_runner, 0)
	_runner.speed = 3
	await get_tree().create_timer(10.0).timeout
	var h := w.hero_of(local)
	HeroActions.cast(_runner, 0, h.x + 300, h.y)
	await get_tree().create_timer(1.0).timeout
	dev_before_shot.emit()
	await get_tree().create_timer(0.5).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("screenshot gespeichert: ", path)
	get_tree().quit()
