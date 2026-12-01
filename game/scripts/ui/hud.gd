class_name Hud
extends CanvasLayer
## HUD, Shop, Game Over (Maze-Umbau der Anzeige folgt in Meilenstein B). Hält keinen Spielzustand:
## liest die Sim und sendet nur Commands über den LevelRunner (ADR-0005).

signal restart_requested
signal shop_item_changed(item_id: String)
signal selection_changed(building_id: int)
signal menu_requested

var runner: LevelRunner
var _shop_row: HFlowContainer   # Shop-Buttons entstehen aus world.shop_order() (Daten), sobald eine Welt existiert
var selected_item := ""
var selected_building := 0

var _gold: Label
var _level: Label
var _hp: Label
var _wave: Label
var _speed_btns: Array[Button] = []
var _shop_btns := {}
var _over: ColorRect
var _over_label: Label
var _hint: Label
var _shop_panel: PanelContainer
var _top_bar: PanelContainer
var _static_tr: Array = []   ## [Control, Property, tr-Schluessel]: bei Sprachwechsel neu gesetzt
var _hover: HoverInfo
var _warn: PanelContainer     ## Basis-in-Gefahr-Banner
var _warn_label: Label
var _pulse := 0.0
const LOW_HP_FRACTION := 0.4

func setup(p_runner: LevelRunner) -> void:
	runner = p_runner
	layer = 2   # über der Vignette der WorldView (Layer 1)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.get_theme()
	add_child(root)
	_build_top(root)
	_build_shop(root)
	_build_warning(root)
	_build_game_over(root)
	_hover = HoverInfo.new()
	root.add_child(_hover)

## Verankert ein Panel so, dass es nach innen wächst (kein Abschneiden am Fensterrand).
func _anchor(c: Control, ax: float, ay: float, gh: int, gv: int, margin := 10.0) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.grow_horizontal = gh
	c.grow_vertical = gv
	c.offset_left = -margin if ax >= 1.0 else (margin if ax <= 0.0 else 0.0)
	c.offset_right = c.offset_left
	c.offset_top = -margin if ay >= 1.0 else (margin if ay <= 0.0 else 0.0)
	c.offset_bottom = c.offset_top

func _label(text := "", variation := "") -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	return l

## Icon (Atlas) als Control für die Kopfzeile.
func _icon(name: String, size := 24.0) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UiTheme.icon(name)
	t.custom_minimum_size = Vector2(size, size)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return t

func _build_top(root: Control) -> void:
	var pc := PanelContainer.new()
	_top_bar = pc
	pc.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 8)
	root.add_child(pc)
	var hb := HFlowContainer.new()   # umbrechen statt abschneiden (kleine/Hochformat-Fenster, UI-Skala)
	hb.add_theme_constant_override("h_separation", 10)
	hb.add_theme_constant_override("v_separation", 4)
	pc.add_child(hb)
	hb.add_child(_icon("gold", 26))
	_gold = _label("", "GoldLabel")
	hb.add_child(_gold)
	hb.add_child(_spacer(14))
	hb.add_child(_icon("wave", 24))
	_level = _label("")   # Bau-/Wellenphase
	hb.add_child(_level)
	hb.add_child(_spacer(14))
	hb.add_child(_icon("heart", 26))
	_hp = _label("", "Big")
	hb.add_child(_hp)
	hb.add_child(_spacer(14))
	hb.add_child(_icon("wave", 24))
	_wave = _label("")
	_wave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(_wave)
	var icons := ["pause", "speed1", "speed2", "speed3"]
	for i in 4:
		var b := Button.new()
		b.icon = UiTheme.icon(icons[i])
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(48, 44)
		_reg(b, "tooltip_text", ["Pause (Leertaste)", "Normal", "Schnell", "Sehr schnell"][i])
		b.pressed.connect(func(): runner.speed = i)
		hb.add_child(b)
		_speed_btns.append(b)
	var mb := Button.new()
	_reg(mb, "text", "Menü")
	mb.custom_minimum_size = Vector2(64, 44)
	_reg(mb, "tooltip_text", "Pausenmenü (Esc)")
	mb.pressed.connect(func(): menu_requested.emit())
	hb.add_child(mb)

func _reg(c: Control, prop: String, key: String) -> void:
	_static_tr.append([c, prop, key])
	c.set(prop, tr(key))

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		for e in _static_tr:
			(e[0] as Control).set(e[1], tr(e[2]))

func _spacer(w: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 0)
	return c

func _build_shop(root: Control) -> void:
	var pc := PanelContainer.new()
	_shop_panel = pc
	_anchor(pc, 0.5, 1.0, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN, 8)
	root.add_child(pc)
	var vb := VBoxContainer.new()
	pc.add_child(vb)
	_hint = _label("", "Hint")
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_hint)
	var hb := HFlowContainer.new()   # bei schmalem Fenster (Hochformat) in mehrere Zeilen umbrechen
	hb.alignment = FlowContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("h_separation", 8)
	hb.add_theme_constant_override("v_separation", 6)
	vb.add_child(hb)
	_shop_row = hb

func _populate_shop(w: SimWorld) -> void:
	var hb := _shop_row
	for id in w.shop_order():
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(176, 60)
		b.set_meta("index", _shop_btns.size())
		b.theme_type_variation = "ShopButton"
		b.icon = Art.tex("building/%s/0" % id)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_on_shop_pressed.bind(id))
		hb.add_child(b)
		_shop_btns[id] = b

func _build_warning(root: Control) -> void:
	_warn = PanelContainer.new()
	_warn.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_warn.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_warn.offset_top = 76
	_warn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warn.visible = false
	root.add_child(_warn)
	_warn_label = _label("", "Big")
	_warn_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	_warn.add_child(_warn_label)

## Von main pro Frame: Mausposition in Kacheln/Zelle fuer das Hover-Info-Panel.
func update_hover(tile_pos: Vector2, cell: Vector2i) -> void:
	if runner == null or runner.world == null:
		return
	var vp := get_viewport()
	var over_ui := vp.gui_get_hovered_control() != null
	var active := not over_ui and selected_item == "" and not OverlayPanel.any_open() and not runner.world.is_lost()
	_hover.update_for(runner.world, tile_pos, cell, vp.get_mouse_position(), active)

func _build_game_over(root: Control) -> void:
	_over = ColorRect.new()
	_over.color = Color(0, 0, 0, 0.65)
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.visible = false
	root.add_child(_over)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.add_child(cc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	cc.add_child(vb)
	var t := _label("", "Huge")
	_reg(t, "text", "Die Basis ist gefallen")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	_over_label = _label("", "Big")
	_over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_over_label)
	var b := Button.new()
	_reg(b, "text", "Neues Spiel")
	b.theme_type_variation = "Primary"
	b.custom_minimum_size = Vector2(200, 50)
	b.pressed.connect(func(): restart_requested.emit())
	vb.add_child(b)

# --- Auswahl ---------------------------------------------------------------

func _on_shop_pressed(id: String) -> void:
	select_item("" if selected_item == id else id)

## Unterkante der Kopfzeile (wird bei kleinen Fenstern zweizeilig).
func top_bar_bottom() -> float:
	return _top_bar.get_global_rect().end.y

## Bildschirmrechteck eines UI-Elements fuer Tutorial-Hervorhebungen (leer, wenn unsichtbar/unbekannt).
## Namen: "wave", "phase", "hp", "gold", "shop:<item_id>".
func target_rect(name: String) -> Rect2:
	var c: Control = null
	match name:
		"wave": c = _wave
		"phase": c = _level
		"hp": c = _hp
		"gold": c = _gold
		_:
			if name.begins_with("shop:"):
				c = _shop_btns.get(name.substr(5)) as Control
	if c == null or not c.is_visible_in_tree():
		return Rect2()
	return c.get_global_rect()

## Tastaturkuerzel 1-4: n-tes Shop-Gebaeude (Reihenfolge wie in den Daten) waehlen bzw. abwaehlen.
func select_shop_index(i: int) -> void:
	if runner == null or runner.world == null:
		return
	var order := runner.world.shop_order()
	if i >= 0 and i < order.size():
		_on_shop_pressed(order[i])

func select_item(id: String) -> void:
	selected_item = id
	if id != "":
		select_building(0)
	shop_item_changed.emit(id)

func select_building(id: int) -> void:
	selected_building = id
	if id != 0:
		selected_item = ""
		shop_item_changed.emit("")
	selection_changed.emit(id)

# --- Aktualisierung --------------------------------------------------------

func _process(delta: float) -> void:
	if runner == null or runner.world == null:
		return
	var w := runner.world
	_shop_panel.custom_minimum_size.x = minf(get_viewport().get_visible_rect().size.x - 16.0, 840.0)
	var gold := w.gold_of(runner.local_player)
	_gold.text = "%d" % gold
	_level.text = tr("Bauphase: %d s") % (w.build_ticks_left() / SimWorld.TICKS_PER_SECOND) if w.director.in_build_phase() else tr("Welle läuft")
	var max_lives: int = w.rules["lives"]
	_hp.text = "%d / %d" % [maxi(w.lives, 0), max_lives]
	_pulse += delta
	var low := not w.is_over() and float(w.lives) <= float(max_lives) * LOW_HP_FRACTION
	_hp.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3).lerp(Color.WHITE, 0.5 + 0.5 * sin(_pulse * 7.0)) if low else UiTheme.TEXT)
	_warn.visible = low
	if low:
		_warn_label.text = tr("Basis in Gefahr! Nur noch %d Lebenspunkte") % maxi(w.lives, 0)
		_warn.modulate.a = 0.88 + 0.12 * sin(_pulse * 7.0)
	_wave.text = tr("Welle %d") % w.wave_number()
	var coop: bool = runner.tick_source != null and runner.tick_source.is_networked()
	for i in _speed_btns.size():
		_speed_btns[i].visible = not coop   # Koop: Takt fix (ADR-0014)
		_speed_btns[i].set_pressed_no_signal(runner.speed == i)
	if _shop_btns.is_empty():
		_populate_shop(w)
	for id in _shop_btns:
		var b: Button = _shop_btns[id]
		var price := w.price_of(id)
		b.text = tr("[%d] %s\n%d Gold") % [int(b.get_meta("index")) + 1, tr(w.shop_name(id)), price]
		b.disabled = false
		b.modulate = Color.WHITE if gold >= price else Color(1, 0.6, 0.6)
		b.set_pressed_no_signal(selected_item == id)
		var tip := ItemInfo.shop_tooltip(tr(w.shop_name(id)), w.shop_defs[id], price, int(b.get_meta("index")) + 1)
		if b.tooltip_text != tip:
			b.tooltip_text = tip
	_hint.text = tr("Kachel anklicken zum Bauen  ·  Rechtsklick/Esc: abbrechen") if selected_item != "" else \
		tr("Mausrad: Zoom  ·  Mittlere Maustaste/WASD: verschieben")
	_over.visible = w.is_over()
	if w.is_over():
		_over_label.text = tr("Erreichte Welle: %d   ·   Gegner besiegt: %d") % [w.wave_number(), w.kills]
