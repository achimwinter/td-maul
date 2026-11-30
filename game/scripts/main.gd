extends Node2D
## Spielstart: baut Runner, Darstellung, Kamera und HUD und verbindet die Eingabe.
## Dev-Hook: `-- --shot=/pfad.png` speichert nach kurzem Autoplay einen Screenshot und beendet.

var runner: LevelRunner
var view: WorldView
var cam: CameraRig
var hud: Hud
var _loading: Label

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.08, 0.10, 0.12))
	runner = LevelRunner.new()
	add_child(runner)
	view = WorldView.new()
	add_child(view)
	cam = CameraRig.new()
	add_child(cam)
	cam.make_current()
	hud = Hud.new()
	add_child(hud)
	hud.setup(runner)
	view.setup(runner)
	hud.restart_requested.connect(_new_game)
	hud.shop_item_changed.connect(func(id): view.ghost_item = id)
	hud.selection_changed.connect(func(id): view.selected_id = id)
	_loading = Label.new()
	_loading.text = "Karte wird erzeugt …"
	_loading.add_theme_font_size_override("font_size", 28)
	_loading.set_anchors_preset(Control.PRESET_CENTER)
	var l := CanvasLayer.new()
	l.layer = 10
	add_child(l)
	l.add_child(_loading)
	_new_game()

func _new_game() -> void:
	_loading.visible = true
	await get_tree().process_frame
	await get_tree().process_frame   # erst Hinweis zeichnen, dann die (kurze) Generierung
	runner.start(randi())
	view.ghost_item = ""
	view.selected_id = 0
	hud.selected_item = ""
	hud.selected_building = 0
	var m := runner.world.map
	cam.bounds = view.map_rect()
	cam.focus(Vector2(m.base) * WorldView.TILE + Vector2.ONE * WorldView.TILE * 0.5, 0.9)
	_loading.visible = false
	runner.speed = 1
	_dev_hook()

func _process(_delta: float) -> void:
	if runner.world == null:
		return
	view.hover_cell = view.cell_at(view.get_global_mouse_position())

func _unhandled_input(event: InputEvent) -> void:
	if runner.world == null or runner.world.is_lost():
		return
	if event is InputEventKey and event.pressed:
		match (event as InputEventKey).keycode:
			KEY_ESCAPE:
				hud.select_item("")
				hud.select_building(0)
			KEY_SPACE:
				runner.speed = 0 if runner.speed != 0 else 1
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			hud.select_item("")
			hud.select_building(0)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_click_cell(view.cell_at(view.get_global_mouse_position()))

func _click_cell(cell: Vector2i) -> void:
	var w := runner.world
	if hud.selected_item != "":
		if w.can_build_at(cell) and w.gold >= w.price_of(hud.selected_item):
			runner.buy(hud.selected_item, cell)
	else:
		var b := w.building_at(cell)
		hud.select_building(b.id if b != null else 0)

# --- Entwickler-Hook: Autoplay + Screenshot -----------------------------------
func _dev_hook() -> void:
	var path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			path = a.substr(7)
	if path == "":
		return
	var w := runner.world
	w.gold = 600
	var road: Array = w.map.roads[0]
	var items := ["single", "area", "gold_gen", "single", "exp_gen", "area", "single", "single"]
	for k in items.size():
		var base_cell: Vector2i = road[6 + k * 2]
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if w.can_build_at(base_cell + d):
				runner.buy(items[k], base_cell + d)
				break
	runner.speed = 3
	cam.focus(Vector2(road[10]) * WorldView.TILE, 1.1)
	await get_tree().create_timer(14.0).timeout
	view.selected_id = w.entities.filter(func(e): return e is Tower)[0].id
	hud.select_building(view.selected_id)
	await get_tree().create_timer(0.5).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("screenshot gespeichert: ", path)
	get_tree().quit()
