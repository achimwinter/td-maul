extends Node2D
## Spielstart: baut Runner, Darstellung, Kamera und HUD und verbindet die Eingabe.
## Dev-Hook: `-- --shot=/pfad.png` speichert nach kurzem Autoplay einen Screenshot und beendet.

var runner: LevelRunner
var ctl: ModeController   ## Darstellung/Eingabe des gewaehlten Modus (ADR-0019); Main kennt keine Modus-Klassen
var cam: CameraRig
var _loading: Label
var menu: MainMenu
var net_overlay: NetOverlay
var options_menu: OptionsMenu
var help_panel: OverlayPanel
var pause_menu: PauseMenu
var _speed_before_pause := 1
var _paused_by_menu := false

func _ready() -> void:
	UiPrefs.load_prefs()
	UiPrefs.apply_all()
	get_window().size_changed.connect(UiPrefs.refresh_scale)
	RenderingServer.set_default_clear_color(Color(0.08, 0.10, 0.12))
	if _arg("--mode=") == "":   # Dev-Hook --mode= (Game-Autoload) hat Vorrang vor dem gespeicherten Modus
		var saved = UiPrefs.get_value("mode")
		Game.mode_id = saved if saved is String and ModeRegistry.has_mode(saved) else ModeRegistry.DEFAULT_ID
	UiPrefs.set_mode(Game.current_mode().id)
	runner = LevelRunner.new()
	runner.mode = Game.current_mode()
	add_child(runner)
	cam = CameraRig.new()
	add_child(cam)
	cam.make_current()
	_install_controller()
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
	help_panel = ctl.create_help(40)
	pause_menu = PauseMenu.new(35)
	for o in [pause_menu, options_menu, help_panel]:
		add_child(o)
	pause_menu.setup(options_menu, help_panel)
	menu.mode_chosen.connect(_switch_mode)
	pause_menu.tutorial_available = true
	pause_menu.tutorial_requested.connect(func(): _new_game(true))
	pause_menu.closed.connect(_on_pause_closed)
	pause_menu.menu_requested.connect(_back_to_menu)
	menu.options_requested.connect(options_menu.open)
	menu.help_requested.connect(func(): help_panel.open())   # Hilfe gehoert zum aktuellen Modus (Moduswechsel tauscht sie)
	menu.solo_chosen.connect(func(): _new_game(not bool(UiPrefs.get_value("tutorial_done"))))   # erster Start: Tutorial
	menu.tutorial_requested.connect(func(): _new_game(true))
	menu.coop_started.connect(_new_coop)
	# Dev-Hook (--shot=...) und Tests ueberspringen das Menue und starten Solo.
	var skip_menu := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot=") or a == "--solo" or a.begins_with("--tutshot="):
			skip_menu = true
	var net_role := WebSelfTest.requested_role()   # Browser-Selbsttest (?nettest=host|join)
	if net_role == "perf":   # Last-Messung (tools/web/perf.mjs, Debug-Export)
		menu.visible = false
		_perf_start()
	elif net_role != "":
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

## Controller (Ansicht, HUD, Tutorial) des aktuellen Modus aufbauen. Ansicht liegt vor der Kamera im Baum
## (Zeichenreihenfolge wie bisher).
func _install_controller() -> void:
	ctl = Game.current_mode().create_controller()
	add_child(ctl)
	move_child(ctl, cam.get_index())
	ctl.setup(runner, cam)
	ctl.restart_requested.connect(func(): _back_to_menu() if Net.in_coop() else _new_game(false))
	ctl.menu_requested.connect(_open_pause)
	ctl.dev_before_shot.connect(_dev_open_overlay)

## Moduswahl im Hauptmenue: Controller/Hilfe tauschen, Daten und Prefs des neuen Modus laden.
func _switch_mode(mode_id: String) -> void:
	if mode_id == Game.mode_id or not ModeRegistry.has_mode(mode_id) or runner.sim != null:
		return
	Net.shutdown()
	Game.mode_id = mode_id
	UiPrefs.set_value("mode", mode_id)
	UiPrefs.set_mode(mode_id)
	runner.mode = Game.current_mode()
	ctl.stop_tutorial()
	remove_child(ctl)
	ctl.queue_free()
	_install_controller()
	ctl.set_game_visible(false)
	help_panel.queue_free()
	help_panel = ctl.create_help(40)
	add_child(help_panel)
	pause_menu.help = help_panel
	menu.set_mode_changed()

func _menu_shot(path: String) -> void:   # Dev-Hook: Screenshot des Hauptmenues
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()

func _set_game_visible(v: bool) -> void:
	ctl.set_game_visible(v)
	menu.visible = not v

func _open_pause() -> void:
	if runner.sim == null or pause_menu.visible:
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
	ctl.stop_tutorial()
	net_overlay.unbind()
	runner.sim = null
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
	var dev_faction := _arg("--faction=")   # Dev: --faction=elves|humans|orcs|undead
	if not runner.start(randi(), _dev_rules(), dev_faction if dev_faction != "" else menu.selected_faction(), menu.selected_bots() if runner.mode.supports_bots() else -1, menu.selected_bot_level() if runner.mode.supports_bots() else ""):
		_loading.visible = false
		_back_to_menu()   # Spieldaten ungueltig (Fehler steht im Log): kein Spiel starten
		return
	_enter_game()
	if with_tutorial and _shot_path() == "":
		ctl.start_tutorial()
		_dev_tutorial_shot()
	else:
		ctl.stop_tutorial()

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
	ctl.enter_game()
	_loading.visible = false
	runner.speed = 1
	_dev_hook()

func _process(_delta: float) -> void:
	if runner.sim == null:
		return
	ctl.update_frame()

func _unhandled_input(event: InputEvent) -> void:
	if runner.sim == null or runner.sim.is_lost() or OverlayPanel.any_open():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_ESCAPE:
				if not ctl.cancel_selection():
					_open_pause()
				return
			KEY_SPACE:
				runner.speed = 0 if runner.speed != 0 else 1
				return
	ctl.handle_input(event)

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
	if path != "":
		ctl.dev_screenshot(path)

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
	ctl.advance_tutorial(n)
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()

## Dev: Last-Szenario im echten Spiel (scripts/core/perf_probe.gd), Ergebnis in window.__result.
func _perf_start() -> void:
	_loading.visible = false
	if not runner.start(7, PerfProbe.rules_override(), ""):
		return
	_enter_game()
	ctl.stop_tutorial()
	var pp := PerfProbe.new()
	add_child(pp)
	await get_tree().process_frame
	pp.start(runner, ctl)
