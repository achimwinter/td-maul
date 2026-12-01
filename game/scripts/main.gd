extends Node2D
## Spielstart: baut Runner, Darstellung, Kamera und HUD und verbindet die Eingabe.
## Dev-Hook: `-- --shot=/pfad.png` speichert nach kurzem Autoplay einen Screenshot und beendet.

var runner: LevelRunner
var view: WorldView
var cam: CameraRig
var hud: Hud
var _loading: Label
var menu: MainMenu
var net_overlay: NetOverlay

func _ready() -> void:
	UiPrefs.load_prefs()
	UiPrefs.apply_all()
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
	hud.restart_requested.connect(func(): _back_to_menu() if Net.in_coop() else _new_game())
	hud.shop_item_changed.connect(func(id): view.ghost_item = id)
	hud.selection_changed.connect(func(id): view.selected_id = id)
	_loading = Label.new()
	_loading.text = tr("Karte wird erzeugt …")
	_loading.add_theme_font_size_override("font_size", 28)
	_loading.set_anchors_preset(Control.PRESET_CENTER)
	var l := CanvasLayer.new()
	l.layer = 10
	add_child(l)
	l.add_child(_loading)
	net_overlay = NetOverlay.new()
	add_child(net_overlay)
	net_overlay.leave_requested.connect(_back_to_menu)
	menu = MainMenu.new()
	add_child(menu)
	menu.solo_chosen.connect(_new_game)
	menu.coop_started.connect(_new_coop)
	# Dev-Hook (--shot=...) und Tests ueberspringen das Menue und starten Solo.
	var skip_menu := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot=") or a == "--solo":
			skip_menu = true
	var net_role := WebSelfTest.requested_role()   # Browser-Selbsttest (?nettest=host|join)
	if net_role != "":
		menu.visible = false
		var st := WebSelfTest.new()
		add_child(st)
		st.start(net_role)
	elif skip_menu:
		_new_game()
	else:
		_set_game_visible(false)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--menushot="):
				_menu_shot(a.substr(11))

func _menu_shot(path: String) -> void:   # Dev-Hook: Screenshot des Hauptmenues
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()

func _set_game_visible(v: bool) -> void:
	hud.visible = v
	view.visible = v
	menu.visible = not v

func _back_to_menu() -> void:
	net_overlay.unbind()
	runner.world = null
	runner.tick_source = null
	_set_game_visible(false)
	menu.show_menu()

func _new_game() -> void:
	_loading.visible = true
	menu.visible = false
	Net.shutdown()
	net_overlay.unbind()
	await get_tree().process_frame
	await get_tree().process_frame   # erst Hinweis zeichnen, dann die (kurze) Generierung
	runner.start(randi(), _dev_rules())
	_enter_game()

func _new_coop(info: Dictionary) -> void:
	_loading.visible = true
	menu.visible = false
	await get_tree().process_frame
	await get_tree().process_frame
	var w := LockstepSession.build_world(info)   # Seed + Regeln vom Host
	runner.start_coop(Net.session, w)
	net_overlay.bind(Net.session)
	_enter_game()

func _enter_game() -> void:
	_set_game_visible(true)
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
func _shot_path() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			return a.substr(7)
	return ""

## Regel-Override fuer den Screenshot-Autoplay (Startgold statt Schreibzugriff auf die Welt).
func _dev_rules() -> Dictionary:
	return {"start_gold": 600} if _shot_path() != "" else {}

func _dev_hook() -> void:
	var path := _shot_path()
	if path == "":
		return
	var w := runner.world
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
