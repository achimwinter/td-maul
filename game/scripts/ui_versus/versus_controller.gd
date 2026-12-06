extends "res://scripts/ui_maul/maul_controller.gd"
## Darstellung/Eingabe von Versus (ADR-0025): das gezeigte Board nutzt die Maul-Ansicht und das Maul-HUD ueber einen
## `BoardRunner`; rechts liegen Mini-Ansichten aller Spieler (Klick = Hauptansicht, Zuschauen), oben die Wellenuhr,
## am Ende die Rangliste. Haelt keinen Spielzustand.

const MINI_SIDE := 128.0

var real: LevelRunner
var proxy: BoardRunner
var _viewed := 0
var _last_speed := 1
var _minis: Dictionary = {}          ## Spieler-id -> MiniBoard
var _mini_box: VBoxContainer
var _layer: CanvasLayer
var _banner: Label
var _result: ColorRect
var _result_label: Label
var _built_for: VersusWorld

func setup(p_runner: Node, p_cam: Node) -> void:
	real = p_runner as LevelRunner
	proxy = BoardRunner.new()
	proxy.real = real
	proxy.mode = ModeRegistry.get_mode("maul")
	super.setup(proxy, p_cam)
	hud.hide_ready = true
	hud.suppress_over = true
	real.world_created.connect(_on_real_world_created)
	real.build_rejected.connect(func(reason: String, cell: Vector2i): proxy.build_rejected.emit(reason, cell))
	_layer = CanvasLayer.new()
	_layer.layer = 3
	add_child(_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.get_theme()
	_layer.add_child(root)
	_mini_box = VBoxContainer.new()
	_mini_box.add_theme_constant_override("separation", 6)
	_mini_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_mini_box.position = Vector2(-MINI_SIDE - 20, 70)
	_mini_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	root.add_child(_mini_box)
	_banner = Label.new()
	_banner.add_theme_font_size_override("font_size", 22)
	_banner.add_theme_color_override("font_color", Color(1, 0.8, 0.4))
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.position = Vector2(-220, 64)
	_banner.custom_minimum_size = Vector2(440, 0)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_banner)
	_build_result(root)

func _build_result(root: Control) -> void:
	_result = ColorRect.new()
	_result.color = Color(0, 0, 0, 0.65)
	_result.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result.visible = false
	root.add_child(_result)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result.add_child(cc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	cc.add_child(vb)
	var title := Label.new()
	title.text = tr("Versus beendet")
	title.add_theme_font_size_override("font_size", 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	_result_label = Label.new()
	_result_label.add_theme_font_size_override("font_size", 22)
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_result_label)
	var b := Button.new()
	b.text = tr("Neues Spiel")
	b.custom_minimum_size = Vector2(200, 50)
	b.pressed.connect(func(): restart_requested.emit())
	vb.add_child(b)

func set_game_visible(v: bool) -> void:
	super.set_game_visible(v)
	if _layer != null:
		_layer.visible = v
	if not v and _result != null:
		_result.visible = false

func start_tutorial() -> void:
	pass   # kein Versus-Tutorial (Maul-Tutorial behandelt Bauphasen/Bereit)

func _versus() -> VersusWorld:
	return real.sim as VersusWorld

func enter_game() -> void:
	var vw := _versus()
	_build_minis(vw)
	proxy.tick_source = real.tick_source
	proxy.local_player = real.local_player
	_viewed = real.local_player if vw.players.has(real.local_player) else vw.players[0]
	_last_speed = real.speed
	proxy.speed = real.speed
	_select_board(_viewed, false)
	super.enter_game()

func _on_real_world_created() -> void:
	var vw := _versus()
	if vw == null:
		return
	proxy.tick_source = real.tick_source
	proxy.local_player = real.local_player
	if not vw.players.has(_viewed):
		_viewed = vw.players[0]
	if _built_for != vw and _minis.size() != vw.players.size():
		_build_minis(vw)
	_select_board(_viewed, false)

## Name: "Du", "Spieler n" oder "Bot n" (n = Spieler-id + 1).
func _name_of(vw: VersusWorld, p: int) -> String:
	if p == real.local_player:
		return tr("Du")
	return (tr("Bot %d") if vw.is_bot(p) else tr("Spieler %d")) % (p + 1)

func _build_minis(vw: VersusWorld) -> void:
	for c in _mini_box.get_children():
		c.queue_free()
	_minis.clear()
	_built_for = vw
	for p in vw.players:
		var m := MiniBoard.new()
		m.player = p
		m.title = _name_of(vw, p)
		m.chosen.connect(_on_mini_chosen)
		_mini_box.add_child(m)
		_minis[p] = m

func _on_mini_chosen(p: int) -> void:
	_select_board(p, true)

## Hauptansicht auf das Board von `p`. Fremde Boards: nur zuschauen (`local_player` = -1).
func _select_board(p: int, refit := true) -> void:
	var vw := _versus()
	if vw == null or vw.board_of(p) == null:
		return
	_viewed = p
	vw.view_player = p
	proxy.sim = vw.board_of(p)
	proxy.local_player = real.local_player if p == real.local_player else -1
	proxy.events.clear()
	proxy.shots.clear()
	hud.select_item("")
	hud.select_building(0)
	proxy.world_created.emit()
	if refit:
		_cam.bounds = view.map_rect()
		_cam.fit(view.map_rect(), 80.0, 118.0)

func update_frame() -> void:
	var vw := _versus()
	if vw == null:
		return
	# Tempo: HUD schreibt auf den Stellvertreter, wirksam ist der echte Runner (Koop: fest)
	proxy.tick_source = real.tick_source
	if proxy.speed != _last_speed:
		real.speed = proxy.speed
	proxy.speed = real.speed
	_last_speed = proxy.speed
	vw.view_player = _viewed
	# Ereignisse/Schuesse des gezeigten Boards an die Ansicht weiterreichen, die uebrigen verwerfen
	for ev in real.events:
		if ev.get("board", _viewed) == _viewed:
			proxy.events.append(ev)
	real.events.clear()
	proxy.shots.append_array(real.shots)
	real.shots.clear()
	hud.status_override = _clock_text(vw)
	_update_banner(vw)
	for p in _minis:
		var m: MiniBoard = _minis[p]
		m.board = vw.board_of(p)
		m.selected = p == _viewed
		m.eliminated = vw.is_eliminated(p)
		m.queue_redraw()
	_update_result(vw)
	super.update_frame()

func _clock_text(vw: VersusWorld) -> String:
	var secs := ceili(float(vw.clock_timer) / SimBase.TICKS_PER_SECOND)
	match vw.clock_phase:
		VersusWorld.PHASE_INITIAL:
			return tr("Start in %d s") % secs
		VersusWorld.PHASE_COUNTDOWN:
			return tr("Nächste Welle in %d s") % secs
		VersusWorld.PHASE_END:
			return tr("Alle Wellen gestartet")
	return tr("Welle läuft")

func _update_banner(vw: VersusWorld) -> void:
	if vw.is_eliminated(real.local_player):
		_banner.text = tr("Du bist ausgeschieden – du schaust zu")
	elif _viewed != real.local_player:
		_banner.text = tr("Du schaust zu: %s") % _name_of(vw, _viewed)
	else:
		_banner.text = ""

func _update_result(vw: VersusWorld) -> void:
	_result.visible = vw.is_over()
	if not _result.visible:
		return
	var lines: Array[String] = []
	var rank := 1
	for p in vw.ranking():
		lines.append("%d. %s" % [rank, _name_of(vw, p)])
		rank += 1
	_result_label.text = "\n".join(lines)

func is_mouse_over_ui() -> bool:
	return super.is_mouse_over_ui() or (_mini_box != null and _mini_box.get_global_rect().has_point(get_viewport().get_mouse_position()))
