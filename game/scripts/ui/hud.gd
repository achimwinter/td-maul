class_name Hud
extends CanvasLayer
## HUD, Shop, Upgrade-Panel, Level-up-Dialog, Game Over. Hält keinen Spielzustand:
## liest die Sim und sendet nur Commands über den LevelRunner (ADR-0005).

signal restart_requested
signal shop_item_changed(item_id: String)
signal selection_changed(building_id: int)

const SHOP_ORDER: Array[String] = ["single", "area", "gold_gen", "exp_gen"]
const SHOP_NAMES := {"single": "Einzelturm", "area": "Flächenturm", "gold_gen": "Goldmine", "exp_gen": "Erfahrungsquelle"}
const OPTION_TEXT := {
	"exp_per_sec": "+1 EXP pro Sekunde",
	"gold_per_sec": "+1 Gold pro Sekunde",
	"dmg_single": "+25 % Schaden\nEinzelturm",
	"dmg_area": "+25 % Schaden\nFlächenturm",
}

var runner: LevelRunner
var selected_item := ""
var selected_building := 0

var _gold: Label
var _level: Label
var _exp_bar: ProgressBar
var _hp: Label
var _wave: Label
var _speed_btns: Array[Button] = []
var _shop_btns := {}
var _up_panel: PanelContainer
var _up_title: Label
var _up_info: Label
var _up_btns := {}
var _lvl_panel: PanelContainer
var _lvl_title: Label
var _lvl_btns: Array[Button] = []
var _over: ColorRect
var _over_label: Label
var _hint: Label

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
	_build_upgrade_panel(root)
	_build_levelup(root)
	_build_game_over(root)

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
	pc.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 8)
	root.add_child(pc)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	pc.add_child(hb)
	hb.add_child(_icon("gold", 26))
	_gold = _label("", "GoldLabel")
	hb.add_child(_gold)
	hb.add_child(_spacer(14))
	hb.add_child(_icon("exp", 24))
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 2)
	_level = _label("")
	_exp_bar = ProgressBar.new()
	_exp_bar.custom_minimum_size = Vector2(180, 10)
	_exp_bar.show_percentage = false
	lv.add_child(_level)
	lv.add_child(_exp_bar)
	hb.add_child(lv)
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
		b.custom_minimum_size = Vector2(48, 36)
		b.tooltip_text = ["Pause (Leertaste)", "Normal", "Schnell", "Sehr schnell"][i]
		b.pressed.connect(func(): runner.speed = i)
		hb.add_child(b)
		_speed_btns.append(b)

func _spacer(w: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 0)
	return c

func _build_shop(root: Control) -> void:
	var pc := PanelContainer.new()
	_anchor(pc, 0.5, 1.0, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN, 8)
	root.add_child(pc)
	var vb := VBoxContainer.new()
	pc.add_child(vb)
	_hint = _label("", "Hint")
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_hint)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	vb.add_child(hb)
	for id in SHOP_ORDER:
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(176, 60)
		b.theme_type_variation = "ShopButton"
		b.icon = Art.tex("building/%s/0" % id)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_on_shop_pressed.bind(id))
		hb.add_child(b)
		_shop_btns[id] = b

func _build_upgrade_panel(root: Control) -> void:
	_up_panel = PanelContainer.new()
	_up_panel.visible = false
	root.add_child(_up_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_up_panel.add_child(vb)
	_up_title = _label("", "Big")
	vb.add_child(_up_title)
	_up_info = _label("", "Hint")
	_up_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_up_info.custom_minimum_size = Vector2(230, 0)
	vb.add_child(_up_info)
	for stat in ["power", "cooldown", "range"]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(230, 40)
		b.pressed.connect(func(): runner.upgrade(selected_building, stat))
		vb.add_child(b)
		_up_btns[stat] = b
	var close := Button.new()
	close.text = "Schließen"
	close.pressed.connect(func(): select_building(0))
	vb.add_child(close)
	_anchor(_up_panel, 1.0, 0.5, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BOTH, 12)

func _build_levelup(root: Control) -> void:
	_lvl_panel = PanelContainer.new()
	_lvl_panel.theme_type_variation = "PanelAccent"
	_lvl_panel.visible = false
	root.add_child(_lvl_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_lvl_panel.add_child(vb)
	_lvl_title = _label("", "Title")
	_lvl_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_lvl_title)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(hb)
	for i in 3:
		var b := Button.new()
		b.custom_minimum_size = Vector2(170, 110)
		b.theme_type_variation = "Choice"
		b.pressed.connect(func(): runner.choose(i))
		hb.add_child(b)
		_lvl_btns.append(b)
	_anchor(_lvl_panel, 0.5, 0.5, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH, 0)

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
	var t := _label("Die Basis ist gefallen", "Huge")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	_over_label = _label("", "Big")
	_over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_over_label)
	var b := Button.new()
	b.text = "Neues Spiel"
	b.theme_type_variation = "Primary"
	b.custom_minimum_size = Vector2(200, 50)
	b.pressed.connect(func(): restart_requested.emit())
	vb.add_child(b)

# --- Auswahl ---------------------------------------------------------------

func _on_shop_pressed(id: String) -> void:
	select_item("" if selected_item == id else id)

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

func _process(_delta: float) -> void:
	if runner == null or runner.world == null:
		return
	var w := runner.world
	_gold.text = "%d" % w.gold + ("  (+%d/s)" % w.gold_per_sec if w.gold_per_sec > 0 else "")
	_level.text = "Level %d   EXP %d / %d" % [w.level, w.exp, w.exp_needed]
	_exp_bar.max_value = w.exp_needed
	_exp_bar.value = w.exp
	_hp.text = "%d / %d" % [maxi(w.base_hp, 0), w.rules["base_hp"]]
	var wc: Dictionary = w.rules["wave"]
	var next_tick: int = wc["first_tick"] + w.wave_number() * wc["interval_ticks"]
	_wave.text = "Welle %d  ·  nächste in %d s" % [w.wave_number(), maxi(0, next_tick - w.tick) / SimWorld.TICKS_PER_SECOND]
	var coop: bool = runner.tick_source != null and runner.tick_source.is_networked()
	for i in _speed_btns.size():
		_speed_btns[i].visible = not coop   # Koop: Takt fix (ADR-0014)
		_speed_btns[i].set_pressed_no_signal(runner.speed == i)
	for id in SHOP_ORDER:
		var b: Button = _shop_btns[id]
		var price := w.price_of(id)
		b.text = "%s\n%d Gold" % [tr(SHOP_NAMES[id]), price]
		b.disabled = false
		b.modulate = Color.WHITE if w.gold >= price else Color(1, 0.6, 0.6)
		b.set_pressed_no_signal(selected_item == id)
	_hint.text = "Kachel anklicken zum Bauen  ·  Rechtsklick/Esc: abbrechen" if selected_item != "" else \
		"Mausrad: Zoom  ·  Mittlere Maustaste/WASD: verschieben  ·  Gebäude anklicken: Upgrades"
	_update_upgrade_panel(w)
	_update_levelup(w)
	_over.visible = w.is_lost()
	if w.is_lost():
		_over_label.text = "Erreichte Welle: %d   ·   Level %d   ·   Gegner besiegt: %d" % [w.wave_number(), w.level, w.kills]

func _update_upgrade_panel(w: SimWorld) -> void:
	var b := w.get_entity(selected_building) as Building if selected_building != 0 else null
	_up_panel.visible = b != null
	if b == null:
		return
	var cfg: Dictionary = w.rules["upgrades"]
	var price := w.upgrade_price(b)
	var affordable := w.gold >= price
	_up_title.text = "%s  (Stufe %d)" % [tr(SHOP_NAMES.get(b.def_id, b.def_id)), b.level]
	if b is Tower:
		var t := b as Tower
		_up_info.text = "Schaden %d · Reichweite %.1f · Cooldown %.2f s" % [t.damage, Fx.to_float(t.range_fx), float(t.cooldown) / SimWorld.TICKS_PER_SECOND]
		_set_up_btn("power", "Schaden  %d → %d" % [t.damage, Building.boost(t.damage, cfg["power_permille"])], price, affordable)
		_set_up_btn("range", "Reichweite  %.1f → %.1f" % [Fx.to_float(t.range_fx), Fx.to_float(Building.boost(t.range_fx, cfg["range_permille"]))], price, affordable)
	else:
		var u := b as Utility
		_up_info.text = "+%d %s alle %.1f s" % [u.amount, "Gold" if u.produces == "gold" else "EXP", float(u.cooldown) / SimWorld.TICKS_PER_SECOND]
		_set_up_btn("power", "Ertrag  %d → %d" % [u.amount, Building.boost(u.amount, cfg["power_permille"])], price, affordable)
		_up_btns["range"].visible = false
	if b is Tower:
		_up_btns["range"].visible = true
	var cd_min: bool = b.cooldown <= int(cfg["min_cooldown"])
	var new_cd := maxi(int(cfg["min_cooldown"]), mini(b.cooldown - 1, b.cooldown * int(cfg["cooldown_permille"]) / 1000))
	_set_up_btn("cooldown", "Cooldown  %.2f → %.2f s" % [float(b.cooldown) / SimWorld.TICKS_PER_SECOND, float(new_cd) / SimWorld.TICKS_PER_SECOND] if not cd_min else "Cooldown  (Minimum)", price, affordable and not cd_min)

func _set_up_btn(stat: String, text: String, price: int, enabled: bool) -> void:
	var b: Button = _up_btns[stat]
	b.text = "%s   [%d Gold]" % [text, price]
	b.disabled = not enabled

func _update_levelup(w: SimWorld) -> void:
	var open := not w.pending_choices.is_empty() and not w.is_lost()
	_lvl_panel.visible = open
	if not open:
		return
	var opts: Array = w.pending_choices[0]
	_lvl_title.text = "Level %d erreicht – wähle eine Belohnung%s" % [w.level, ("  (+%d weitere)" % (w.pending_choices.size() - 1)) if w.pending_choices.size() > 1 else ""]
	for i in 3:
		_lvl_btns[i].text = tr(OPTION_TEXT[opts[i]])
