class_name Hud
extends CanvasLayer
## HUD, Shop, Auswahl/Verkauf, Bereit-Knopf, Game Over/Sieg. Hält keinen Spielzustand: liest die Sim (Texte aus
## `HudModel`) und sendet nur Commands über den LevelRunner (ADR-0005).

signal restart_requested
signal shop_item_changed(item_id: String)
signal selection_changed(building_id: int)
signal menu_requested
signal path_toggled(on: bool)
signal combine_started(from_cell: Vector2i)

var runner: LevelRunner
var sim_world: SimWorld:   ## die Maul-Welt des Runners (der Runner selbst kennt nur SimBase)
	get: return runner.sim as SimWorld
var _shop_row: HFlowContainer   # Shop-Buttons entstehen aus world.shop_order() (Daten), sobald eine Welt existiert
var selected_item := ""
var selected_building := 0
var combine_from := Vector2i(-1, -1)   ## Kombinieren: erster Turm gewaehlt, zweiter wird angeklickt (-1 = aus)
var show_path := true           ## Pfad-Overlay (Anzeige, kein Spielzustand)
var preview: BuildPreview       ## von main pro Frame aus der View uebernommen (Geisterbild-Vorschau)

var _gold: Label
var _others: Label
var _pathlen: Label
var _ready_btn: Button
var _path_btn: Button
var _sel_row: HBoxContainer
var _sel_label: Label
var _sell_btn: Button
var _keep_btn: Button
var _combine_btn: Button
var _hand_label: Label
var _cards_sig := ""
var _card_ids: Array[String] = []     ## Reihenfolge der Kartenknoepfe (Tasten 1..n)
var _toast: PanelContainer
var _toast_label: Label
var _toast_t := 0.0
var _over_title: Label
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
	_build_toast(root)
	_build_game_over(root)
	runner.build_rejected.connect(func(reason: String, _cell: Vector2i): toast(BuildPreview.reason_text(reason)))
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
	_others = _label("", "Hint")
	hb.add_child(_others)
	hb.add_child(_spacer(10))
	hb.add_child(_icon("wave", 24))
	_level = _label("")   # Bau-/Wellenphase
	hb.add_child(_level)
	hb.add_child(_spacer(10))
	hb.add_child(_icon("heart", 26))
	_hp = _label("", "Big")
	hb.add_child(_hp)
	hb.add_child(_spacer(10))
	_wave = _label("")
	hb.add_child(_wave)
	_pathlen = _label("")
	hb.add_child(_pathlen)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(fill)
	_ready_btn = Button.new()
	_ready_btn.toggle_mode = true
	_ready_btn.theme_type_variation = "Primary"
	_ready_btn.custom_minimum_size = Vector2(120, 44)
	_reg(_ready_btn, "tooltip_text", "Bauphase beenden, sobald alle bereit sind (B)")
	_ready_btn.pressed.connect(toggle_ready)
	hb.add_child(_ready_btn)
	_path_btn = Button.new()
	_path_btn.toggle_mode = true
	_path_btn.button_pressed = show_path
	_path_btn.custom_minimum_size = Vector2(64, 44)
	_reg(_path_btn, "text", "Weg")
	_reg(_path_btn, "tooltip_text", "Kürzesten Weg der Gegner ein-/ausblenden (P)")
	_path_btn.toggled.connect(func(on: bool): set_show_path(on))
	hb.add_child(_path_btn)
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
	_sel_row = HBoxContainer.new()
	_sel_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_sel_row.add_theme_constant_override("separation", 12)
	_sel_row.visible = false
	vb.add_child(_sel_row)
	_sel_label = _label("", "Big")
	_sel_row.add_child(_sel_label)
	_keep_btn = Button.new()
	_keep_btn.theme_type_variation = "Primary"
	_keep_btn.custom_minimum_size = Vector2(130, 44)
	_reg(_keep_btn, "text", "Behalten")
	_reg(_keep_btn, "tooltip_text", "Diesen Turm behalten; die anderen platzierten Türme der Hand werden zu Steinen (K)")
	_keep_btn.pressed.connect(keep_selected)
	_sel_row.add_child(_keep_btn)
	_combine_btn = Button.new()
	_combine_btn.custom_minimum_size = Vector2(150, 44)
	_reg(_combine_btn, "text", "Kombinieren")
	_reg(_combine_btn, "tooltip_text", "Mit einem zweiten gleichen Turm zu einer höheren Stufe verschmelzen (C)")
	_combine_btn.pressed.connect(begin_combine)
	_sel_row.add_child(_combine_btn)
	_sell_btn = Button.new()
	_sell_btn.custom_minimum_size = Vector2(190, 44)
	_sell_btn.pressed.connect(sell_selected)
	_sel_row.add_child(_sell_btn)
	_hand_label = _label("", "Hint")
	_hand_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hand_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_hand_label)
	var hb := HFlowContainer.new()   # bei schmalem Fenster (Hochformat) in mehrere Zeilen umbrechen
	hb.alignment = FlowContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("h_separation", 8)
	hb.add_theme_constant_override("v_separation", 6)
	vb.add_child(hb)
	_shop_row = hb

## Kartenknoepfe neu aufbauen (Handkarten gruppiert + kaufbare Steine); nur wenn sich Hand/Shop aendern.
func _refresh_cards(w: SimWorld) -> void:
	var local := runner.local_player
	var groups := HudModel.hand_groups(w, local)
	var sig := JSON.stringify(groups) + str(w.buyable_order())
	if sig == _cards_sig:
		return
	_cards_sig = sig
	for c in _shop_row.get_children():
		c.queue_free()
	_shop_btns.clear()
	_card_ids.clear()
	var entries: Array = []
	for g in groups:
		entries.append([g["id"], g["count"]])
	for id in w.buyable_order():
		entries.append([id, 0])
	for e in entries:
		var id: String = e[0]
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(176, 60)
		b.set_meta("index", _card_ids.size())
		b.set_meta("count", e[1])
		b.theme_type_variation = "ShopButton"
		b.icon = TowerLook.icon(w.shop_defs[id])
		b.add_theme_color_override("icon_normal_color", TowerLook.tint(w.shop_defs[id]))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_on_shop_pressed.bind(id))
		_shop_row.add_child(b)
		_shop_btns[id] = b
		_card_ids.append(id)
	if selected_item != "" and not _shop_btns.has(selected_item):
		select_item("")   # Karte aufgebraucht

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

func _build_toast(root: Control) -> void:
	_toast = PanelContainer.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = 124
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	root.add_child(_toast)
	_toast_label = _label("", "Big")
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
	_toast.add_child(_toast_label)

## Kurze Meldung (z.B. Ablehnungsgrund eines Bauversuchs).
func toast(text: String) -> void:
	if text == "":
		return
	_toast_label.text = text
	_toast_t = 2.6
	_toast.visible = true

## Von main pro Frame: Mausposition in Kacheln/Zelle fuer das Hover-Info-Panel.
func update_hover(tile_pos: Vector2, cell: Vector2i) -> void:
	if runner == null or sim_world == null:
		return
	var vp := get_viewport()
	var over_ui := vp.gui_get_hovered_control() != null
	var active := not over_ui and selected_item == "" and not OverlayPanel.any_open() and not sim_world.is_lost()
	_hover.update_for(sim_world, tile_pos, cell, vp.get_mouse_position(), active)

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
	_over_title = _label("", "Huge")
	_over_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_over_title)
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

## Maus liegt über einem HUD-Element (kein Bauen/Geisterbild darunter).
func is_mouse_over_ui() -> bool:
	return get_viewport().gui_get_hovered_control() != null

func toggle_ready() -> void:
	if runner == null or sim_world == null:
		return
	MaulActions.ready(runner, not sim_world.is_ready(runner.local_player))

func set_show_path(on: bool) -> void:
	show_path = on
	_path_btn.set_pressed_no_signal(on)
	path_toggled.emit(on)

## Ausgewaehlten Turm der offenen Ziehung behalten (Command; die Sim entscheidet).
func keep_selected() -> void:
	if runner == null or sim_world == null or selected_building == 0:
		return
	var b := sim_world.get_entity(selected_building) as Building
	if b != null and b.alive and b.owner_id == runner.local_player:
		MaulActions.keep(runner, b.cell)
	select_building(0)

## Kombinieren starten: der gewaehlte Turm bleibt (hoehere Stufe), als Naechstes wird der Partner angeklickt.
func begin_combine() -> void:
	if runner == null or sim_world == null or selected_building == 0:
		return
	var b := sim_world.get_entity(selected_building) as Building
	if b == null or not b.alive or b.owner_id != runner.local_player:
		return
	combine_from = Vector2i(-1, -1) if combine_from == b.cell else b.cell
	combine_started.emit(combine_from)

func cancel_combine() -> void:
	combine_from = Vector2i(-1, -1)
	combine_started.emit(combine_from)

## Ausgewaehlten eigenen Turm verkaufen (Command; die Sim entscheidet).
func sell_selected() -> void:
	if runner == null or sim_world == null or selected_building == 0:
		return
	var b := sim_world.get_entity(selected_building) as Building
	if b != null and b.alive and b.owner_id == runner.local_player:
		MaulActions.sell(runner, b.cell)
	select_building(0)

## Unterkante der Kopfzeile (wird bei kleinen Fenstern zweizeilig).
func top_bar_bottom() -> float:
	return _top_bar.get_global_rect().end.y

## Bildschirmrechteck eines UI-Elements fuer Tutorial-Hervorhebungen (leer, wenn unsichtbar/unbekannt).
## Namen: "wave", "phase", "hp", "gold", "shop:<item_id>".
func target_rect(name: String) -> Rect2:
	var c: Control = null
	match name:
		"wave": c = _wave
		"ready": c = _ready_btn
		"path": c = _path_btn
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
	if runner == null or sim_world == null:
		return
	if i >= 0 and i < _card_ids.size():
		_on_shop_pressed(_card_ids[i])

func select_item(id: String) -> void:
	selected_item = id
	if id != "":
		select_building(0)
		combine_from = Vector2i(-1, -1)
	shop_item_changed.emit(id)

func select_building(id: int) -> void:
	selected_building = id
	combine_from = Vector2i(-1, -1)
	if id != 0:
		selected_item = ""
		shop_item_changed.emit("")
	selection_changed.emit(id)

# --- Aktualisierung --------------------------------------------------------

func _process(delta: float) -> void:
	if runner == null or sim_world == null:
		return
	var w := sim_world
	_shop_panel.custom_minimum_size.x = minf(get_viewport().get_visible_rect().size.x - 16.0, 840.0)
	var gold := w.gold_of(runner.local_player)
	_gold.text = "%d" % gold
	_others.text = HudModel.others_gold_text(w, runner.local_player)
	_level.text = HudModel.phase_text(w) + HudModel.pause_suffix(runner.is_frozen_solo(), w.in_build_phase())
	var max_lives: int = w.rules["lives"]
	_hp.text = HudModel.lives_text(w)
	_pulse += delta
	var low := not w.is_over() and float(w.lives) <= float(max_lives) * LOW_HP_FRACTION
	_hp.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3).lerp(Color.WHITE, 0.5 + 0.5 * sin(_pulse * 7.0)) if low else UiTheme.TEXT)
	_warn.visible = low
	if low:
		_warn_label.text = tr("Basis in Gefahr! Nur noch %d Lebenspunkte") % maxi(w.lives, 0)
		_warn.modulate.a = 0.88 + 0.12 * sin(_pulse * 7.0)
	_wave.text = HudModel.wave_text(w)
	_pathlen.text = HudModel.path_text(w)
	var rs := HudModel.ready_state(w, runner.local_player)
	_ready_btn.visible = rs["visible"]
	_ready_btn.text = rs["text"]
	_ready_btn.set_pressed_no_signal(rs["pressed"])
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast.visible = _toast_t > 0.0
	var coop: bool = runner.tick_source != null and runner.tick_source.is_networked()
	for i in _speed_btns.size():
		_speed_btns[i].visible = not coop   # Koop: Takt fix (ADR-0014)
		_speed_btns[i].set_pressed_no_signal(runner.speed == i)
	_refresh_cards(w)
	_hand_label.text = HudModel.draw_text(w, runner.local_player)
	_hand_label.visible = _hand_label.text != ""
	var building := w.in_build_phase()
	for id in _shop_btns:
		var b: Button = _shop_btns[id]
		var count: int = b.get_meta("count")
		var free := count > 0   # Handkarte: kostenlos
		var price := w.price_of(id)
		if free:
			b.text = tr("[%d] %s ×%d\nHandkarte") % [int(b.get_meta("index")) + 1, tr(w.shop_name(id)), count]
		else:
			b.text = tr("[%d] %s\n%d Gold") % [int(b.get_meta("index")) + 1, tr(w.shop_name(id)), price]
		b.disabled = not building
		b.modulate = Color.WHITE if (free or gold >= price) else Color(1, 0.6, 0.6)
		b.set_pressed_no_signal(selected_item == id)
		var tip := ItemInfo.shop_tooltip(tr(w.shop_name(id)), w.shop_defs[id], 0 if free else price, int(b.get_meta("index")) + 1)
		if b.tooltip_text != tip:
			b.tooltip_text = tip
	_update_selection(w)
	if combine_from.x >= 0:
		_hint.text = tr("Zweiten gleichen Turm anklicken (grün markiert)  ·  Esc: abbrechen")
		_hint.remove_theme_color_override("font_color")
	elif selected_item != "":
		_hint.text = preview.summary() if preview != null and preview.item == selected_item and preview.cell.x >= 0 \
			else tr("Kachel anklicken zum Bauen  ·  Rechtsklick/Esc: abbrechen")
		_hint.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45) if preview != null and not preview.ok and preview.cell.x >= 0 \
			and preview.item == selected_item else UiTheme.TEXT)
	else:
		_hint.text = tr("Mausrad: Zoom  ·  Mittlere Maustaste/WASD: verschieben")
		_hint.remove_theme_color_override("font_color")
	var state := HudModel.over_state(w)
	_over.visible = state != ""
	if state != "":
		_over_title.text = HudModel.over_title(state)
		_over_label.text = HudModel.over_stats(w)

func _update_selection(w: SimWorld) -> void:
	var b: Building = w.get_entity(selected_building) as Building if selected_building != 0 else null
	if b != null and not b.alive:
		b = null
	if selected_building != 0 and b == null:
		selected_building = 0
		selection_changed.emit(0)
	_sel_row.visible = b != null
	if b == null:
		combine_from = Vector2i(-1, -1)
		return
	var info := HudModel.selection(w, b, runner.local_player)
	_keep_btn.visible = info["can_keep"]
	_combine_btn.visible = info["can_combine"]
	_combine_btn.set_pressed_no_signal(combine_from.x >= 0)
	_sel_label.text = info["text"]
	_sell_btn.visible = info["can_sell"]
	_sell_btn.text = info["sell_text"]
	_sell_btn.disabled = not info["sell_enabled"]
