class_name MainMenu
extends CanvasLayer
## Hauptmenue und Koop-Lobby (Copy/Paste-Signaling, ADR-0009). Haelt keinen Spielzustand:
## nutzt den Net-Autoload (Sitzung) und meldet nur "Solo" bzw. "Koop gestartet".

signal solo_chosen
signal coop_started(info: Dictionary)
signal options_requested
signal help_requested
signal tutorial_requested
signal mode_chosen(mode_id: String)   ## Moduswahl im Hauptmenue (Main tauscht Darstellung/Controller)

enum Page { MENU, HOST, JOIN }

var _page := Page.MENU
var _rules: Dictionary
var _shop: Dictionary
var _root: Control
var _menu_box: VBoxContainer
var _lobby_box: VBoxContainer
var _title: Label
var _subtitle: Label
var _hint: Label
var _out_label: Label
var _out: TextEdit
var _copy_btn: Button
var _in_label: Label
var _in: TextEdit
var _in_btn: Button
var _status: Label
var _start_btn: Button
var _step := 0
var _single: Array = []          ## Widgets der Ein-Code-Ansicht (Beitreten)
var _slots_box: VBoxContainer
var _slots_scroll: ScrollContainer
var _add_btn: Button
var _slots: Dictionary = {}      ## peer_id -> {out, in}

func _init() -> void:
	layer = 20

func _ready() -> void:
	_load_mode_data()
	_root = ColorRect.new()
	(_root as ColorRect).color = Color(0.06, 0.08, 0.11, 1.0)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiTheme.get_theme()
	add_child(_root)
	_build_all()

func _load_mode_data() -> void:
	var mode := Game.current_mode()
	_rules = mode.load_rules()
	_shop = mode.load_shop()

## Nach einem Moduswechsel: Daten des neuen Modus laden und das Menue neu aufbauen.
func set_mode_changed() -> void:
	_load_mode_data()
	if _root != null:
		_build_all()

func _build_all() -> void:
	for c in _root.get_children():
		_root.remove_child(c)
		c.queue_free()
	_slots.clear()
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_root.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(520, 0)
	vb.add_theme_constant_override("separation", 12)
	center.add_child(vb)
	_title = _label(tr("TD Maul"), 40)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_title)
	_subtitle = _label("", 16)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.theme_type_variation = "Hint"
	vb.add_child(_subtitle)
	_build_menu(vb)
	_build_lobby(vb)
	_show_page(_page)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _root != null and _page == Page.MENU:
		_build_all.call_deferred()

func _label(text: String, size := 16) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 48)
	b.pressed.connect(cb)
	return b

func _build_menu(parent: Control) -> void:
	_menu_box = VBoxContainer.new()
	_menu_box.add_theme_constant_override("separation", 10)
	parent.add_child(_menu_box)
	_menu_box.add_child(_mode_row())
	_menu_box.add_child(_button(tr("Solo"), func(): solo_chosen.emit()))
	_menu_box.add_child(_button(tr("Koop hosten"), func(): _open(true)))
	_menu_box.add_child(_button(tr("Koop beitreten"), func(): _open(false)))
	_menu_box.add_child(_button(tr("Tutorial"), func(): tutorial_requested.emit()))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var opt := _button(tr("Optionen"), func(): options_requested.emit())
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hlp := _button(tr("Hilfe"), func(): help_requested.emit())
	hlp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(opt)
	row.add_child(hlp)
	_menu_box.add_child(row)

## Moduswahl: je registriertem Modus ein Umschalt-Knopf (Maul/Rogue), der aktive ist gedrueckt.
func _mode_row() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var cap := _label(tr("Spielmodus"), 14)
	cap.theme_type_variation = "Hint"
	box.add_child(cap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var group := ButtonGroup.new()
	for id in ModeRegistry.ids():
		var m := ModeRegistry.get_mode(id)
		var b := Button.new()
		b.text = tr(m.title_key)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = id == Game.mode_id
		b.custom_minimum_size = Vector2(0, 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): mode_chosen.emit(id))
		row.add_child(b)
	box.add_child(row)
	return box

func _build_lobby(parent: Control) -> void:
	_lobby_box = VBoxContainer.new()
	_lobby_box.add_theme_constant_override("separation", 8)
	parent.add_child(_lobby_box)
	_hint = _label("")
	_lobby_box.add_child(_hint)
	_in_label = _label("")
	_in = TextEdit.new()
	_in.custom_minimum_size = Vector2(0, 90)
	_in.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_in.placeholder_text = tr("Code hier einfügen")
	var paste := _button(tr("Einfügen"), func(): _in.text = DisplayServer.clipboard_get())
	_in_btn = _button("", _submit_code)
	var in_row := HBoxContainer.new()
	in_row.add_child(paste)
	in_row.add_child(_in_btn)
	_in_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_out_label = _label("")
	_out = TextEdit.new()
	_out.custom_minimum_size = Vector2(0, 90)
	_out.editable = false
	_out.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_copy_btn = _button(tr("Code kopieren"), func(): DisplayServer.clipboard_set(_out.text))
	_status = _label("", 18)
	_start_btn = _button(tr("Spiel starten"), _start)
	var back := _button(tr("Zurück"), _back)
	_single = [_out_label, _out, _copy_btn, _in_label, _in, in_row]
	for c in _single:
		_lobby_box.add_child(c)
	_slots_scroll = ScrollContainer.new()
	_slots_scroll.custom_minimum_size = Vector2(0, 300)
	_slots_box = VBoxContainer.new()
	_slots_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slots_box.add_theme_constant_override("separation", 14)
	_slots_scroll.add_child(_slots_box)
	_lobby_box.add_child(_slots_scroll)
	_add_btn = _button(tr("Weiteren Mitspieler einladen"), _add_slot)
	_lobby_box.add_child(_add_btn)
	for c in [_status, _start_btn, back]:
		_lobby_box.add_child(c)

func _show_page(p: Page) -> void:
	_page = p
	_menu_box.visible = p == Page.MENU
	_lobby_box.visible = p != Page.MENU
	_start_btn.visible = p == Page.HOST
	for w in _single:
		w.visible = p == Page.JOIN
	_slots_scroll.visible = p == Page.HOST
	_add_btn.visible = p == Page.HOST
	for c in _slots_box.get_children():
		c.queue_free()
	_slots.clear()
	var mode := Game.current_mode()
	_subtitle.text = tr(mode.subtitle_key) if p == Page.MENU else tr("Modus: %s") % tr(mode.title_key)
	if p == Page.MENU:
		_title.text = tr("TD Maul")
		return
	_title.text = tr("Koop hosten") if p == Page.HOST else tr("Koop beitreten")
	_out.text = ""
	_in.text = ""
	_step = 0
	_start_btn.disabled = true
	if p == Page.HOST:
		_hint.text = tr("1. Schicke jedem Mitspieler seinen Einladungscode (bis zu 3 Mitspieler).\n2. Füge dessen Antwortcode ein und drücke Verbinden.\n3. Starte das Spiel.")
	else:
		_hint.text = tr("1. Füge den Einladungscode des Hosts ein.\n2. Schicke den erzeugten Antwortcode zurück.\n3. Der Host startet das Spiel.")
		_out_label.text = tr("Antwortcode (an Host schicken):")
		_in_label.text = tr("Einladungscode des Hosts:")
		_in_btn.text = tr("Code übernehmen")

func _open(as_host: bool) -> void:
	var err: String = Net.open(as_host, _rules, _shop)
	_show_page(Page.HOST if as_host else Page.JOIN)
	if err != "":
		_set_status(err, true)
		return
	Net.signaling.code_ready.connect(_on_code)
	Net.transport.failed.connect(func(t: String): _set_status(t, true))
	Net.session.failed.connect(func(t: String): _set_status(t, true))
	Net.session.roster_changed.connect(_refresh_status)
	Net.session.started.connect(func(info: Dictionary): coop_started.emit(info))
	if as_host:
		_set_status(tr("Einladungscode wird erzeugt ..."))
		_add_slot()
	else:
		_set_status(tr("Warte auf Einladungscode."))

func _add_slot() -> void:
	if Net.transport == null:
		return
	var id: int = Net.transport.prepare_slot()
	if id == 0:
		_set_status(tr("Kein weiterer Platz (max. 4 Spieler)."), true)
		return
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.add_child(_label(tr("Mitspieler %d - Einladungscode (an ihn schicken):") % (id - 1)))
	var out := TextEdit.new()
	out.custom_minimum_size = Vector2(0, 70)
	out.editable = false
	out.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.add_child(out)
	var row1 := HBoxContainer.new()
	var copy := _button(tr("Code kopieren"), func(): DisplayServer.clipboard_set(out.text))
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(copy)
	row1.add_child(_button(tr("Neuer Code"), func():
		out.text = ""
		Net.transport.prepare_slot(id)))
	box.add_child(row1)
	box.add_child(_label(tr("Antwortcode von Mitspieler %d:") % (id - 1)))
	var inp := TextEdit.new()
	inp.custom_minimum_size = Vector2(0, 70)
	inp.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	inp.placeholder_text = tr("Code hier einfügen")
	box.add_child(inp)
	var row2 := HBoxContainer.new()
	row2.add_child(_button(tr("Einfügen"), func(): inp.text = DisplayServer.clipboard_get()))
	var go := _button(tr("Verbinden"), func():
		var err: String = Net.signaling.submit_code(inp.text)
		_set_status(err if err != "" else tr("Code übernommen, verbinde ..."), err != ""))
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(go)
	box.add_child(row2)
	_slots_box.add_child(box)
	_slots[id] = {"out": out, "in": inp}
	_add_btn.disabled = _slots.size() >= 3

func _on_code(to: int, code: String) -> void:
	if _page == Page.HOST and _slots.has(to):
		_slots[to]["out"].text = code
	else:
		_out.text = code
	_set_status(tr("Code bereit: kopieren und senden.") if _page == Page.HOST else tr("Antwortcode bereit: kopieren und an den Host senden. Dann warten ..."))

func _submit_code() -> void:
	if Net.signaling == null:
		return
	var err: String = Net.signaling.submit_code(_in.text)
	if err != "":
		_set_status(err, true)
	else:
		_set_status(tr("Code übernommen, verbinde ..."))

func _refresh_status() -> void:
	var s: LockstepSession = Net.session
	if s == null:
		return
	if _page == Page.HOST:
		_start_btn.disabled = s.players.size() < 2
		_set_status(tr("Spieler verbunden: %d") % s.players.size() if s.players.size() > 1 else tr("Warte auf Mitspieler ..."))
	else:
		_set_status(tr("Verbunden. Warte auf den Start durch den Host ... (Spieler: %d)") % s.players.size())

func _set_status(text: String, error := false) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", Color(1, 0.45, 0.4) if error else Color(0.8, 0.95, 0.8))

func _start() -> void:
	if Net.session == null:
		return
	Net.session.host_start(randi(), _rules.duplicate(true), _shop)

func _back() -> void:
	Net.shutdown()
	_show_page(Page.MENU)

## Von main aufrufbar: Menü wieder zeigen (z.B. nach Spielende/Abbruch).
func show_menu() -> void:
	Net.shutdown()
	_show_page(Page.MENU)
	visible = true
