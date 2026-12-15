class_name HeroHud
extends CanvasLayer
## HUD des Hero-Modus: Gold/Einkommen/Team-Leben oben, Held (Stufe, EP, Leben, Mana) und Faehigkeitsknoepfe unten,
## rechts Einheiten senden und Verbesserungen kaufen. Haelt keinen Spielzustand (nur Anzeigezustand: Reiter, Ziel, Menge):
## liest die Sim (Texte aus `HeroHudModel`) und sendet Commands ueber den LevelRunner (`HeroActions`, ADR-0005).

signal restart_requested
signal menu_requested
signal ability_pressed(index: int)
signal learn_pressed(index: int)

const SIDE_W := 300.0
const BOTTOM_H := 176.0
const COUNTS := [1, 5, 10]

var runner: LevelRunner
var sim_world: HeroWorld:
	get: return runner.sim as HeroWorld
var armed := -1                ## vom Controller: scharf gestellte Faehigkeit (Hinweis + Hervorhebung)
var side_open := true

var _static_tr: Array = []
var _gold: Label
var _income: Label
var _team_box: HBoxContainer
var _team_labels: Array[Label] = []
var _speed_btns: Array[Button] = []
var _side_btn: Button
var _side: PanelContainer
var _tab_units: Button
var _tab_upgrades: Button
var _target_box: HBoxContainer
var _target_btns: Dictionary = {}
var _count_btns: Array[Button] = []
var _list_box: VBoxContainer
var _unit_btns: Dictionary = {}       ## unit_id -> Button
var _upg_btns: Dictionary = {}        ## upgrade_id -> Button
var _units_page: VBoxContainer
var _upg_page: VBoxContainer
var _target := -1
var _count := 1
var _page := 0
var _hero_name: Label
var _hero_level: Label
var _xp_bar: ProgressBar
var _xp_label: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _mana_bar: ProgressBar
var _mana_label: Label
var _hero_status: Label
var _hero_points: Label
var _ab_btns: Array[Button] = []
var _ab_cd: Array[ProgressBar] = []
var _ab_learn: Array[Button] = []
var _hint: Label
var _bottom: PanelContainer
var _bottom_wrap: VBoxContainer
var _toast: PanelContainer
var _toast_label: Label
var _toast_t := 0.0
var _over: ColorRect
var _over_title: Label
var _over_label: Label
var _built_sig := ""

func setup(p_runner: LevelRunner) -> void:
	runner = p_runner
	layer = 2
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.get_theme()
	add_child(root)
	_build_top(root)
	_build_bottom(root)
	_build_side(root)
	_build_toast(root)
	_build_game_over(root)
	runner.build_rejected.connect(func(code: String, _cell: Vector2i): toast(HeroHudModel.reject_text(code)))
	side_open = get_viewport().get_visible_rect().size.x >= 1000.0

func _label(text := "", variation := "") -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	return l

func _reg(c: Control, prop: String, key: String) -> void:
	_static_tr.append([c, prop, key])
	c.set(prop, tr(key))

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		for e in _static_tr:
			(e[0] as Control).set(e[1], tr(e[2]))
		_built_sig = ""   # Listen mit uebersetzten Namen neu aufbauen

func _icon(name: String, size := 24.0) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UiTheme.icon(name)
	t.custom_minimum_size = Vector2(size, size)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return t

# --- Aufbau --------------------------------------------------------------------------------------

func _build_top(root: Control) -> void:
	var pc := PanelContainer.new()
	pc.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 8)
	root.add_child(pc)
	var hb := HFlowContainer.new()
	hb.add_theme_constant_override("h_separation", 12)
	hb.add_theme_constant_override("v_separation", 4)
	pc.add_child(hb)
	hb.add_child(_icon("gold", 26))
	_gold = _label("", "GoldLabel")
	hb.add_child(_gold)
	_income = _label("", "Hint")
	hb.add_child(_income)
	_team_box = HBoxContainer.new()
	_team_box.add_theme_constant_override("separation", 14)
	hb.add_child(_team_box)
	for i in 3:
		var l := _label("", "Big")
		_team_labels.append(l)
		_team_box.add_child(l)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(fill)
	_side_btn = Button.new()
	_side_btn.toggle_mode = true
	_side_btn.custom_minimum_size = Vector2(150, 44)
	_reg(_side_btn, "text", "Einheiten (B)")
	_reg(_side_btn, "tooltip_text", "Einheiten senden und Verbesserungen kaufen (B)")
	_side_btn.pressed.connect(toggle_side)
	hb.add_child(_side_btn)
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

func _bar(color: Color) -> Array:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(230, 20)
	var bar := ProgressBar.new()
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.show_percentage = false
	bar.max_value = 1000
	bar.add_theme_stylebox_override("fill", UiTheme.box(color, color.lightened(0.3), 1, 5, 0))
	holder.add_child(bar)
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 13)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(l)
	return [holder, bar, l]

func _build_bottom(root: Control) -> void:
	var wrap := VBoxContainer.new()
	wrap.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	wrap.grow_horizontal = Control.GROW_DIRECTION_BOTH
	wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	wrap.offset_bottom = -8
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(wrap)
	_hint = _label("", "Hint")
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wrap.add_child(_hint)
	_bottom = PanelContainer.new()
	wrap.add_child(_bottom)
	_bottom_wrap = wrap
	var hb := HFlowContainer.new()
	hb.add_theme_constant_override("h_separation", 12)
	hb.add_theme_constant_override("v_separation", 6)
	_bottom.add_child(hb)
	var hero := VBoxContainer.new()
	hero.add_theme_constant_override("separation", 2)
	hb.add_child(hero)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	hero.add_child(head)
	_hero_name = _label("", "Big")
	head.add_child(_hero_name)
	_hero_level = _label("", "GoldLabel")
	head.add_child(_hero_level)
	var xp := _bar(UiTheme.EXP)
	hero.add_child(xp[0])
	_xp_bar = xp[1]
	_xp_label = xp[2]
	var hp := _bar(Color("4caf50"))
	hero.add_child(hp[0])
	_hp_bar = hp[1]
	_hp_label = hp[2]
	var mana := _bar(Color("3f6fd8"))
	hero.add_child(mana[0])
	_mana_bar = mana[1]
	_mana_label = mana[2]
	_hero_status = _label("", "Hint")
	_hero_status.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
	hero.add_child(_hero_status)
	_hero_points = _label("", "Hint")
	_hero_points.add_theme_color_override("font_color", Color("a8e08c"))
	hero.add_child(_hero_points)
	for i in HeroActor.RANKS:
		var slot := VBoxContainer.new()
		slot.add_theme_constant_override("separation", 3)
		var b := Button.new()
		b.custom_minimum_size = Vector2(160, 64)
		b.toggle_mode = true
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.theme_type_variation = "ShopButton"
		b.pressed.connect(func(): ability_pressed.emit(i))
		slot.add_child(b)
		var cd := ProgressBar.new()
		cd.custom_minimum_size = Vector2(0, 6)
		cd.show_percentage = false
		cd.max_value = 1000
		cd.add_theme_stylebox_override("fill", UiTheme.box(Color("e0a040"), Color("e0a040"), 0, 3, 0))
		slot.add_child(cd)
		var lb := Button.new()
		lb.theme_type_variation = "Primary"
		lb.custom_minimum_size = Vector2(0, 38)
		lb.add_theme_font_size_override("font_size", 15)
		lb.pressed.connect(func(): learn_pressed.emit(i))
		slot.add_child(lb)
		hb.add_child(slot)
		_ab_btns.append(b)
		_ab_cd.append(cd)
		_ab_learn.append(lb)

func _build_side(root: Control) -> void:
	_side = PanelContainer.new()
	_side.anchor_left = 1.0
	_side.anchor_right = 1.0
	_side.anchor_top = 0.0
	_side.anchor_bottom = 1.0
	_side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_side.offset_left = -SIDE_W - 8
	_side.offset_right = -8
	_side.offset_top = 70
	_side.offset_bottom = -BOTTOM_H - 12
	root.add_child(_side)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_side.add_child(vb)
	var tabs := HBoxContainer.new()
	var group := ButtonGroup.new()
	_tab_units = Button.new()
	_tab_units.toggle_mode = true
	_tab_units.button_group = group
	_tab_units.button_pressed = true
	_tab_units.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_units.custom_minimum_size = Vector2(0, 40)
	_reg(_tab_units, "text", "Einheiten")
	_tab_units.pressed.connect(func(): _set_page(0))
	tabs.add_child(_tab_units)
	_tab_upgrades = Button.new()
	_tab_upgrades.toggle_mode = true
	_tab_upgrades.button_group = group
	_tab_upgrades.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_upgrades.custom_minimum_size = Vector2(0, 40)
	_reg(_tab_upgrades, "text", "Verbesserungen")
	_tab_upgrades.pressed.connect(func(): _set_page(1))
	tabs.add_child(_tab_upgrades)
	vb.add_child(tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(SIDE_W - 24, 120)
	vb.add_child(scroll)
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_list_box)
	_units_page = VBoxContainer.new()
	_units_page.add_theme_constant_override("separation", 6)
	_list_box.add_child(_units_page)
	_upg_page = VBoxContainer.new()
	_upg_page.add_theme_constant_override("separation", 6)
	_list_box.add_child(_upg_page)
	_upg_page.visible = false
	_target_box = HBoxContainer.new()
	_target_box.add_theme_constant_override("separation", 4)
	_units_page.add_child(_target_box)
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 4)
	_units_page.add_child(crow)
	var cgroup := ButtonGroup.new()
	for n in COUNTS:
		var cb := Button.new()
		cb.toggle_mode = true
		cb.button_group = cgroup
		cb.text = "×%d" % n
		cb.button_pressed = n == _count
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 36)
		cb.pressed.connect(func(): _count = n)
		crow.add_child(cb)
		_count_btns.append(cb)

func _build_toast(root: Control) -> void:
	_toast = PanelContainer.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = 80
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	root.add_child(_toast)
	_toast_label = _label("", "Big")
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
	_toast.add_child(_toast_label)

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
	var m := Button.new()
	_reg(m, "text", "Menü")
	m.custom_minimum_size = Vector2(200, 44)
	m.pressed.connect(func(): menu_requested.emit())
	vb.add_child(m)

# --- Aktionen ------------------------------------------------------------------------------------

func toast(text: String) -> void:
	if text == "":
		return
	_toast_label.text = text
	_toast_t = 2.6
	_toast.visible = true

func toggle_side() -> void:
	side_open = not side_open

func _set_page(p: int) -> void:
	_page = p
	_units_page.visible = p == 0
	_upg_page.visible = p == 1

func is_mouse_over_ui() -> bool:
	return get_viewport().gui_get_hovered_control() != null

## Knopfzeile der Einheiten und Upgrades aus den Daten der Welt (nur bei Aenderung der Daten).
func _rebuild(w: HeroWorld) -> void:
	var sig := "%s|%s|%d" % [str(w.unit_ids), str(w.upgrade_ids), w.players.size()]
	if sig == _built_sig:
		return
	_built_sig = sig
	for b in _unit_btns.values():
		b.queue_free()
	for b in _upg_btns.values():
		b.queue_free()
	_unit_btns.clear()
	_upg_btns.clear()
	for id in HeroHudModel.unit_order(w):
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 56)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.theme_type_variation = "ShopButton"
		var uid: String = id
		b.pressed.connect(func(): _send(uid))
		_units_page.add_child(b)
		_unit_btns[id] = b
	for id in w.upgrade_ids:
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 56)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.theme_type_variation = "ShopButton"
		var uid: String = id
		b.pressed.connect(func(): HeroActions.upgrade(runner, uid))
		_upg_page.add_child(b)
		_upg_btns[id] = b
	for b in _target_btns.values():
		b.queue_free()
	_target_btns.clear()

func _send(unit_id: String) -> void:
	var w := sim_world
	if w == null or _target < 0:
		return
	var st := HeroHudModel.unit_state(w, runner.local_player, unit_id, _count, _target)
	if not st["enabled"]:
		toast(st["why"])
		return
	HeroActions.send_units(runner, unit_id, _count, _target)

func _sync_targets(w: HeroWorld) -> void:
	var ts := HeroHudModel.targets(w, runner.local_player)
	_target = HeroHudModel.fix_target(w, runner.local_player, _target)
	var sig := str(ts)
	if _target_box.get_meta("sig", "") != sig:
		_target_box.set_meta("sig", sig)
		for c in _target_box.get_children():
			c.queue_free()
		_target_btns.clear()
		var group := ButtonGroup.new()
		if ts.size() > 1:
			var cap := _label(tr("Ziel:"), "Hint")
			_target_box.add_child(cap)
		for p in ts:
			var b := Button.new()
			b.toggle_mode = true
			b.button_group = group
			b.text = HeroHudModel.target_text(p)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(0, 36)
			var pid: int = p
			b.pressed.connect(func(): _target = pid)
			_target_box.add_child(b)
			_target_btns[p] = b
	for p in _target_btns:
		_target_btns[p].set_pressed_no_signal(p == _target)

# --- Aktualisierung ------------------------------------------------------------------------------

func _process(delta: float) -> void:
	var w := sim_world
	if runner == null or w == null:
		return
	var local := runner.local_player
	var pos := w.players.find(local)
	if pos < 0:
		return
	_rebuild(w)
	_gold.text = "%d" % w.gold_of(local)
	_income.text = "%s · %s" % [HeroHudModel.income_text(w, local), tr("nächste Zahlung in %d s") % HeroHudModel.income_in(w)]
	var lines := HeroHudModel.team_lines(w, local)
	for i in _team_labels.size():
		_team_labels[i].visible = i < lines.size()
		if i < lines.size():
			_team_labels[i].text = lines[i]["text"]
			_team_labels[i].add_theme_color_override("font_color", UiTheme.TEXT if lines[i]["alive"] else Color(0.6, 0.6, 0.6))
	var coop: bool = runner.tick_source != null and runner.tick_source.is_networked()
	for i in _speed_btns.size():
		_speed_btns[i].visible = not coop
		_speed_btns[i].set_pressed_no_signal(runner.speed == i)
	_bottom_wrap.custom_minimum_size.x = minf(get_viewport().get_visible_rect().size.x - 16.0, 940.0)
	_side.visible = side_open
	_side_btn.set_pressed_no_signal(side_open)
	_update_hero(w, pos)
	if side_open:
		_sync_targets(w)
		_update_lists(w, local)
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast.visible = _toast_t > 0.0
	var state := HeroHudModel.over_state(w, local)
	_over.visible = state != ""
	if state != "":
		_over_title.text = HeroHudModel.over_title(state)
		_over_label.text = HeroHudModel.over_stats(w, local)

func _update_hero(w: HeroWorld, pos: int) -> void:
	var st := HeroHudModel.hero_state(w, pos)
	_hero_name.text = st["name"]
	_hero_level.text = st["level_text"]
	_xp_bar.value = st["xp_pm"]
	_xp_label.text = st["xp_text"]
	_hp_bar.value = 1000 * st["hp"] / maxi(st["hp_max"], 1)
	_hp_label.text = st["hp_text"]
	_mana_bar.value = 1000 * st["mana"] / maxi(st["mana_max"], 1)
	_mana_label.text = st["mana_text"]
	_hero_status.text = st["status"]
	_hero_status.visible = st["status"] != ""
	_hero_points.text = st["points_text"]
	_hero_points.visible = st["points_text"] != ""
	for i in HeroActor.RANKS:
		var a := HeroHudModel.ability_state(w, pos, i)
		var b := _ab_btns[i]
		b.text = "[%d] %s\n%s" % [i + 1, a["name"], a["line"]]
		b.tooltip_text = a["tip"] + ("\n" + a["why"] if a["why"] != "" else "")
		b.disabled = a["rank"] <= 0 or a["passive"]
		b.modulate = Color.WHITE if (a["ready"] or a["passive"] or a["rank"] <= 0) else Color(1, 0.75, 0.7)
		b.set_pressed_no_signal(armed == i)
		_ab_cd[i].value = a["cd_pm"]
		_ab_learn[i].visible = a["can_learn"]
		_ab_learn[i].text = "+ %s" % a["learn_text"]
		_ab_learn[i].tooltip_text = tr("Fertigkeitspunkt einsetzen (Umschalt+%d)") % (i + 1)
	if armed >= 0:
		_hint.text = tr("Ziel anklicken · Rechtsklick/Esc: abbrechen")
	else:
		_hint.text = tr("Klick: Held bewegen · 1-4: Fähigkeiten · Umschalt+1-4: lernen · B: Einheiten · H: Held zeigen")

func _update_lists(w: HeroWorld, local: int) -> void:
	for id in _unit_btns:
		var st := HeroHudModel.unit_state(w, local, id, _count, _target)
		var b: Button = _unit_btns[id]
		b.text = st["text"]
		b.tooltip_text = st["tip"] + ("\n" + st["why"] if st["why"] != "" else "")
		b.disabled = not st["enabled"] and st["why"] != tr("Zu wenig Gold")
		b.modulate = Color.WHITE if st["affordable"] else Color(1, 0.6, 0.6)
	for id in _upg_btns:
		var st := HeroHudModel.upgrade_state(w, local, id)
		var b: Button = _upg_btns[id]
		b.text = st["text"]
		b.tooltip_text = st["tip"]
		b.disabled = st["maxed"]
		b.modulate = Color.WHITE if st["affordable"] else Color(1, 0.6, 0.6)
