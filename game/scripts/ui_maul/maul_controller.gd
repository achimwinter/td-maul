extends ModeController
## Darstellung und Eingabe des Maul-Modus (aus `Main` herausgeloest, ADR-0019): Welt-Ansicht, HUD, Tutorial,
## Bauen/Verkaufen/Behalten/Kombinieren per Maus, Touch und Tasten, Dev-Screenshot-Hook.

var view: WorldView
var hud: Hud
var tutorial: Tutorial
var _runner: LevelRunner
var _cam: CameraRig
var _touch_cell := Vector2i(-1, -1)   ## Touch: erster Tipp zeigt die Vorschau, zweiter auf dieselbe Kachel baut

func setup(p_runner: Node, p_cam: Node) -> void:
	super.setup(p_runner, p_cam)
	_runner = p_runner as LevelRunner
	_cam = p_cam as CameraRig
	view = WorldView.new()
	add_child(view)
	hud = Hud.new()
	add_child(hud)
	hud.setup(_runner)
	view.setup(_runner)
	hud.restart_requested.connect(func(): restart_requested.emit())
	hud.menu_requested.connect(func(): menu_requested.emit())
	hud.shop_item_changed.connect(func(id): view.ghost_item = id; _touch_cell = Vector2i(-1, -1))
	hud.path_toggled.connect(func(on): view.show_path = on)
	hud.selection_changed.connect(func(id): view.selected_id = id)
	tutorial = Tutorial.new()
	add_child(tutorial)

func create_help(layer: int) -> OverlayPanel:
	return HelpPanel.new(layer)

func set_game_visible(v: bool) -> void:
	hud.visible = v
	view.visible = v

func enter_game() -> void:
	set_game_visible(true)
	view.ghost_item = ""
	view.selected_id = 0
	hud.selected_item = ""
	hud.selected_building = 0
	view.show_path = hud.show_path
	_touch_cell = Vector2i(-1, -1)
	_cam.bounds = view.map_rect()
	_cam.fit(view.map_rect(), 80.0, 118.0)   # ganzes Feld im Blick (HUD oben/unten abgezogen)

func update_frame() -> void:
	var mp := view.get_global_mouse_position()
	view.hover_cell = Vector2i(-1, -1) if hud.is_mouse_over_ui() else view.cell_at(mp)   # kein Geisterbild unter dem HUD
	hud.preview = view.preview
	view.combine_targets = _combine_targets()
	hud.update_hover(mp / WorldView.TILE, view.cell_at(mp))

func is_mouse_over_ui() -> bool:
	return hud.is_mouse_over_ui()

## Moegliche Partner des Kombinierens (fuer die Hervorhebung); leer, wenn kein Kombinieren laeuft.
func _combine_targets() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if hud.combine_from.x < 0:
		return out
	var w := _runner.sim as SimWorld
	for b in w.buildings:
		if b.alive and w.preview_combine(_runner.local_player, hud.combine_from, b.cell) == "":
			out.append(b.cell)
	return out

func cancel_selection() -> bool:
	if hud.combine_from.x >= 0:
		hud.cancel_combine()
		return true
	if hud.selected_item != "" or hud.selected_building != 0:
		hud.select_item("")
		hud.select_building(0)
		return true
	return false

func handle_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		match key:
			KEY_B:
				hud.toggle_ready()
			KEY_P:
				hud.set_show_path(not hud.show_path)
			KEY_X, KEY_DELETE:
				hud.sell_selected()
			KEY_K:
				hud.keep_selected()
			KEY_C:
				hud.begin_combine()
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
				_click_cell(view.cell_at(view.get_global_mouse_position()), true)
			elif not touch and mb.pressed:
				_click_cell(view.cell_at(view.get_global_mouse_position()), false)

static func _digit(key: int) -> int:
	return key - KEY_1 + 1 if key >= KEY_1 and key <= KEY_9 else key - KEY_KP_1 + 1

## Linksklick/Tipp auf eine Kachel: mit gewähltem Turm bauen (Vorschau prüft; ungültig => Grund als Meldung),
## sonst eigenen Turm auswählen (Verkaufen im HUD). Touch: erster Tipp zeigt nur die Vorschau.
func _click_cell(cell: Vector2i, touch := false) -> void:
	var w := _runner.sim as SimWorld
	if hud.selected_item != "":
		if touch and cell != _touch_cell:
			_touch_cell = cell
			view.hover_cell = cell
			return
		_touch_cell = Vector2i(-1, -1)
		var p := BuildPreview.evaluate(w, _runner.local_player, hud.selected_item, cell)
		if p.ok:
			MaulActions.build(_runner, hud.selected_item, cell)
		else:
			hud.toast(p.summary())
			view.flash_cell(cell)
	elif hud.combine_from.x >= 0:
		var reason := w.preview_combine(_runner.local_player, hud.combine_from, cell)
		if reason == "":
			MaulActions.combine(_runner, hud.combine_from, cell)
			hud.cancel_combine()
		else:
			hud.toast(BuildPreview.reason_text(reason))
			view.flash_cell(cell)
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

## Dev: Autoplay (Hand platzieren, Steine kaufen, behalten), Screenshot nach kurzer Laufzeit.
func dev_screenshot(path: String) -> void:
	var w := _runner.sim as SimWorld
	var maze_path := w.map.path_cells()
	var items: Array = w.hands[_runner.local_player].duplicate()   # Zug-Mechanik: Hand platzieren, Steine kaufen
	items.append_array(["stone", "stone", "stone"])
	var kept := Vector2i(-1, -1)
	for k in items.size():
		var base_cell: Vector2i = maze_path[6 + k * 2]
		for d in Pathing.DIRS:
			if w.can_build_at(base_cell + d):
				MaulActions.build(_runner, items[k], base_cell + d)
				if kept.x < 0 and k < w.hands[_runner.local_player].size():
					kept = base_cell + d
				break
	await get_tree().create_timer(1.0).timeout
	if kept.x >= 0:
		MaulActions.keep(_runner, kept)
	_runner.speed = 3
	_cam.focus(Vector2(maze_path[10]) * WorldView.TILE, 1.1)
	await get_tree().create_timer(14.0).timeout
	view.selected_id = w.entities.filter(func(e): return e is Tower)[0].id
	hud.select_building(view.selected_id)
	# Dev-Overlay (Pause/Optionen/Hilfe) uebernimmt Main vor dem Speichern (`dev_open_overlay`).
	dev_before_shot.emit()
	await get_tree().create_timer(0.5).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("screenshot gespeichert: ", path)
	get_tree().quit()
