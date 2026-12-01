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
var options_menu: OptionsMenu
var help_panel: HelpPanel
var pause_menu: PauseMenu
var tutorial: Tutorial
var _speed_before_pause := 1
var _paused_by_menu := false
var _touch_cell := Vector2i(-1, -1)   ## Touch: erster Tipp zeigt die Vorschau, zweiter auf dieselbe Kachel baut

func _ready() -> void:
	UiPrefs.load_prefs()
	UiPrefs.apply_all()
	get_window().size_changed.connect(UiPrefs.refresh_scale)
	RenderingServer.set_default_clear_color(Color(0.08, 0.10, 0.12))
	var mode := Game.current_mode()
	runner = LevelRunner.new()
	runner.mode = mode
	add_child(runner)
	view = mode.create_view() as WorldView
	add_child(view)
	cam = CameraRig.new()
	add_child(cam)
	cam.make_current()
	hud = mode.create_hud() as Hud
	add_child(hud)
	hud.setup(runner)
	view.setup(runner)
	hud.restart_requested.connect(func(): _back_to_menu() if Net.in_coop() else _new_game(false))
	hud.shop_item_changed.connect(func(id): view.ghost_item = id; _touch_cell = Vector2i(-1, -1))
	hud.path_toggled.connect(func(on): view.show_path = on)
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
	options_menu = OptionsMenu.new(40)
	help_panel = HelpPanel.new(40)
	pause_menu = PauseMenu.new(35)
	for o in [pause_menu, options_menu, help_panel]:
		add_child(o)
	pause_menu.setup(options_menu, help_panel)
	pause_menu.tutorial_available = true
	pause_menu.tutorial_requested.connect(func(): _new_game(true))
	tutorial = mode.create_tutorial() as Tutorial
	add_child(tutorial)
	pause_menu.closed.connect(_on_pause_closed)
	pause_menu.menu_requested.connect(_back_to_menu)
	hud.menu_requested.connect(_open_pause)
	menu.options_requested.connect(options_menu.open)
	menu.help_requested.connect(help_panel.open)
	menu.solo_chosen.connect(func(): _new_game(not bool(UiPrefs.get_value("tutorial_done"))))   # erster Start: Tutorial
	menu.tutorial_requested.connect(func(): _new_game(true))
	menu.coop_started.connect(_new_coop)
	# Dev-Hook (--shot=...) und Tests ueberspringen das Menue und starten Solo.
	var skip_menu := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot=") or a == "--solo" or a.begins_with("--tutshot="):
			skip_menu = true
	var net_role := WebSelfTest.requested_role()   # Browser-Selbsttest (?nettest=host|join)
	if net_role != "":
		menu.visible = false
		var st := WebSelfTest.new()
		add_child(st)
		st.start(net_role)
	elif skip_menu:
		_new_game(_arg("--tutshot=") != "")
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

func _open_pause() -> void:
	if runner.world == null or pause_menu.visible:
		return
	var coop := Net.in_coop()
	pause_menu.coop = coop
	if not coop:
		_speed_before_pause = runner.speed   # exakt merken (auch 0 = vorher pausiert)
		runner.speed = 0
		_paused_by_menu = true
	pause_menu.open()

func _on_pause_closed() -> void:
	if _paused_by_menu:
		_paused_by_menu = false
		runner.speed = _speed_before_pause

func _back_to_menu() -> void:
	tutorial.stop()
	net_overlay.unbind()
	runner.world = null
	runner.tick_source = null
	_set_game_visible(false)
	menu.show_menu()

func _new_game(with_tutorial := false) -> void:
	_loading.visible = true
	menu.visible = false
	Net.shutdown()
	net_overlay.unbind()
	await get_tree().process_frame
	await get_tree().process_frame   # erst Hinweis zeichnen, dann die (kurze) Generierung
	if not runner.start(randi(), _dev_rules()):
		_loading.visible = false
		_back_to_menu()   # Spieldaten ungueltig (Fehler steht im Log): kein Spiel starten
		return
	_enter_game()
	if with_tutorial and _shot_path() == "":
		tutorial.start(runner, hud, cam)
		_dev_tutorial_shot()
	else:
		tutorial.stop()

func _new_coop(info: Dictionary) -> void:
	_loading.visible = true
	menu.visible = false
	await get_tree().process_frame
	await get_tree().process_frame
	var w := LockstepSession.build_world(info, runner.mode)   # Seed + Regeln vom Host
	if w == null:
		_loading.visible = false
		Net.shutdown()
		_back_to_menu()
		return
	runner.start_coop(Net.session, w)
	net_overlay.bind(Net.session)
	_enter_game()

func _enter_game() -> void:
	_set_game_visible(true)
	view.ghost_item = ""
	view.selected_id = 0
	hud.selected_item = ""
	hud.selected_building = 0
	view.show_path = hud.show_path
	_touch_cell = Vector2i(-1, -1)
	cam.bounds = view.map_rect()
	cam.fit(view.map_rect(), 80.0, 118.0)   # ganzes Feld im Blick (HUD oben/unten abgezogen)
	_loading.visible = false
	runner.speed = 1
	_dev_hook()

func _process(_delta: float) -> void:
	if runner.world == null:
		return
	var mp := view.get_global_mouse_position()
	view.hover_cell = Vector2i(-1, -1) if hud.is_mouse_over_ui() else view.cell_at(mp)   # kein Geisterbild unter dem HUD
	hud.preview = view.preview
	view.combine_targets = _combine_targets()
	hud.update_hover(mp / WorldView.TILE, view.cell_at(mp))

## Moegliche Partner des Kombinierens (fuer die Hervorhebung); leer, wenn kein Kombinieren laeuft.
func _combine_targets() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if hud.combine_from.x < 0:
		return out
	var w := runner.world
	for b in w.buildings:
		if b.alive and w.preview_combine(runner.local_player, hud.combine_from, b.cell) == "":
			out.append(b.cell)
	return out

func _unhandled_input(event: InputEvent) -> void:
	if runner.world == null or runner.world.is_lost() or OverlayPanel.any_open():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		match key:
			KEY_ESCAPE:
				if hud.combine_from.x >= 0:
					hud.cancel_combine()
				elif hud.selected_item != "" or hud.selected_building != 0:
					hud.select_item("")
					hud.select_building(0)
				else:
					_open_pause()
			KEY_SPACE:
				runner.speed = 0 if runner.speed != 0 else 1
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
			if touch and not mb.pressed and not cam.touch_moved:
				_click_cell(view.cell_at(view.get_global_mouse_position()), true)
			elif not touch and mb.pressed:
				_click_cell(view.cell_at(view.get_global_mouse_position()), false)

static func _digit(key: int) -> int:
	return key - KEY_1 + 1 if key >= KEY_1 and key <= KEY_9 else key - KEY_KP_1 + 1

## Linksklick/Tipp auf eine Kachel: mit gewähltem Turm bauen (Vorschau prüft; ungültig => Grund als Meldung),
## sonst eigenen Turm auswählen (Verkaufen im HUD). Touch: erster Tipp zeigt nur die Vorschau.
func _click_cell(cell: Vector2i, touch := false) -> void:
	var w := runner.world
	if hud.selected_item != "":
		if touch and cell != _touch_cell:
			_touch_cell = cell
			view.hover_cell = cell
			return
		_touch_cell = Vector2i(-1, -1)
		var p := BuildPreview.evaluate(w, runner.local_player, hud.selected_item, cell)
		if p.ok:
			runner.build(hud.selected_item, cell)
		else:
			hud.toast(p.summary())
			view.flash_cell(cell)
	elif hud.combine_from.x >= 0:
		var reason := w.preview_combine(runner.local_player, hud.combine_from, cell)
		if reason == "":
			runner.combine(hud.combine_from, cell)
			hud.cancel_combine()
		else:
			hud.toast(BuildPreview.reason_text(reason))
			view.flash_cell(cell)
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
	var maze_path := w.map.path_cells()
	var items: Array = w.hands[runner.local_player].duplicate()   # Zug-Mechanik: Hand platzieren, Steine kaufen
	items.append_array(["stone", "stone", "stone"])
	var kept := Vector2i(-1, -1)
	for k in items.size():
		var base_cell: Vector2i = maze_path[6 + k * 2]
		for d in Pathing.DIRS:
			if w.can_build_at(base_cell + d):
				runner.build(items[k], base_cell + d)
				if kept.x < 0 and k < w.hands[runner.local_player].size():
					kept = base_cell + d
				break
	await get_tree().create_timer(1.0).timeout
	if kept.x >= 0:
		runner.keep(kept)
	runner.speed = 3
	cam.focus(Vector2(maze_path[10]) * WorldView.TILE, 1.1)
	await get_tree().create_timer(14.0).timeout
	view.selected_id = w.entities.filter(func(e): return e is Tower)[0].id
	hud.select_building(view.selected_id)
	_dev_open_overlay()
	await get_tree().create_timer(0.5).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("screenshot gespeichert: ", path)
	get_tree().quit()

## Dev: `--open=pause|options|help` oeffnet vor dem Screenshot ein Overlay; `--scale=1.5` setzt die UI-Skala.
func _dev_open_overlay() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scale="):
			UiPrefs.set_value("ui_scale", float(a.substr(8)))
		if a.begins_with("--locale="):
			UiPrefs.set_value("locale", a.substr(9))
		if a == "--open=pause":
			_open_pause()
		elif a == "--open=options":
			options_menu.open()
		elif a == "--open=help":
			help_panel.open()

func _arg(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""

## Dev: `--tutshot=/pfad.png --tutstep=N` startet das Tutorial, springt zu Schritt N und speichert einen Screenshot.
func _dev_tutorial_shot() -> void:
	var path := _arg("--tutshot=")
	if path == "":
		return
	var n := int(_arg("--tutstep="))
	for i in n:
		tutorial.model.advance()
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()
