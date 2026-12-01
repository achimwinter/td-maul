extends ModeController
## Darstellung und Eingabe des Rogue-Modus (aus dem frueheren `Main` herausgeloest, ADR-0019).

var view: RogueWorldView
var hud: RogueHud
var tutorial: RogueTutorial
var _runner: LevelRunner
var _cam: CameraRig

func setup(p_runner: Node, p_cam: Node) -> void:
	super.setup(p_runner, p_cam)
	_runner = p_runner as LevelRunner
	_cam = p_cam as CameraRig
	view = RogueWorldView.new()
	add_child(view)
	hud = RogueHud.new()
	add_child(hud)
	hud.setup(_runner)
	view.setup(_runner)
	hud.restart_requested.connect(func(): restart_requested.emit())
	hud.menu_requested.connect(func(): menu_requested.emit())
	hud.shop_item_changed.connect(func(id): view.ghost_item = id)
	hud.selection_changed.connect(func(id): view.selected_id = id)
	tutorial = RogueTutorial.new()
	add_child(tutorial)

func create_help(layer: int) -> OverlayPanel:
	return RogueHelpPanel.new(layer)

func set_game_visible(v: bool) -> void:
	hud.visible = v
	view.visible = v

func enter_game() -> void:
	set_game_visible(true)
	view.ghost_item = ""
	view.selected_id = 0
	hud.selected_item = ""
	hud.selected_building = 0
	var m := (_runner.sim as RogueSimWorld).map
	_cam.bounds = view.map_rect()
	_cam.focus(Vector2(m.base) * RogueWorldView.TILE + Vector2.ONE * RogueWorldView.TILE * 0.5, 0.9)

func update_frame() -> void:
	var mp := view.get_global_mouse_position()
	view.hover_cell = view.cell_at(mp)
	hud.update_hover(mp / RogueWorldView.TILE, view.hover_cell)

func is_mouse_over_ui() -> bool:
	return false

func cancel_selection() -> bool:
	if hud.selected_item != "" or hud.selected_building != 0:
		hud.select_item("")
		hud.select_building(0)
		return true
	return false

func handle_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		match key:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4:
				hud.select_shop_index(_digit(key) - 1)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var touch := mb.device == InputEvent.DEVICE_ID_EMULATION   # vom Touchscreen emuliert
		if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			hud.select_item("")
			hud.select_building(0)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			# Maus: beim Druecken. Touch: erst beim Loslassen und nur ohne Ziehen/Zoomen (Pan-Geste).
			if touch and not mb.pressed and not _cam.touch_moved:
				_click_cell(view.cell_at(view.get_global_mouse_position()))
			elif not touch and mb.pressed:
				_click_cell(view.cell_at(view.get_global_mouse_position()))

static func _digit(key: int) -> int:
	return key - KEY_1 + 1 if key >= KEY_1 and key <= KEY_9 else key - KEY_KP_1 + 1

func _click_cell(cell: Vector2i) -> void:
	var w := _runner.sim as RogueSimWorld
	if hud.selected_item != "":
		if w.can_build_at(cell) and w.gold >= w.price_of(hud.selected_item):
			RogueActions.buy(_runner, hud.selected_item, cell)
	else:
		var b := w.building_at(cell)
		hud.select_building(b.id if b != null else 0)

func start_tutorial() -> void:
	tutorial.start(_runner, hud, _cam)

func stop_tutorial() -> void:
	tutorial.stop()

func advance_tutorial(steps: int) -> void:
	for i in steps:
		tutorial.model.advance()

func dev_screenshot(path: String) -> void:
	var w := _runner.sim as RogueSimWorld
	var road: Array = w.map.roads[0]
	var items := ["single", "area", "gold_gen", "single", "exp_gen", "area", "single", "single"]
	for k in items.size():
		var base_cell: Vector2i = road[6 + k * 2]
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if w.can_build_at(base_cell + d):
				RogueActions.buy(_runner, items[k], base_cell + d)
				break
	_runner.speed = 3
	_cam.focus(Vector2(road[10]) * RogueWorldView.TILE, 1.1)
	await get_tree().create_timer(14.0).timeout
	view.selected_id = w.entities.filter(func(e): return e is RogueTower)[0].id
	hud.select_building(view.selected_id)
	dev_before_shot.emit()
	await get_tree().create_timer(0.5).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("screenshot gespeichert: ", path)
	get_tree().quit()
