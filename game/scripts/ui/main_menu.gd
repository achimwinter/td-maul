class_name MainMenu
extends CanvasLayer
## Hauptmenue und Koop-Lobby (Copy/Paste-Signaling, ADR-0009). Haelt keinen Spielzustand:
## nutzt den Net-Autoload (Sitzung) und meldet nur "Solo" bzw. "Koop gestartet".

signal solo_chosen
signal coop_started(info: Dictionary)

enum Page { MENU, HOST, JOIN }

var _page := Page.MENU
var _rules: Dictionary
var _shop: Dictionary
var _root: Control
var _menu_box: VBoxContainer
var _lobby_box: VBoxContainer
var _title: Label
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

func _init() -> void:
	layer = 20

func _ready() -> void:
	_rules = Registry.load_json("res://data/rules.json")
	_shop = Registry.load_dir("res://data/shop")
	_root = ColorRect.new()
	(_root as ColorRect).color = Color(0.06, 0.08, 0.11, 1.0)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(560, 0)
	vb.add_theme_constant_override("separation", 12)
	center.add_child(vb)
	_title = _label(tr("TD Rogue"), 40)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_title)
	_build_menu(vb)
	_build_lobby(vb)
	_show_page(Page.MENU)

func _label(text: String, size := 16) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(cb)
	return b

func _build_menu(parent: Control) -> void:
	_menu_box = VBoxContainer.new()
	_menu_box.add_theme_constant_override("separation", 10)
	parent.add_child(_menu_box)
	_menu_box.add_child(_button(tr("Solo"), func(): solo_chosen.emit()))
	_menu_box.add_child(_button(tr("Koop hosten"), func(): _open(true)))
	_menu_box.add_child(_button(tr("Koop beitreten"), func(): _open(false)))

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
	_in.placeholder_text = tr("Code hier einfuegen")
	var paste := _button(tr("Einfuegen"), func(): _in.text = DisplayServer.clipboard_get())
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
	var back := _button(tr("Zurueck"), _back)
	for c in [_out_label, _out, _copy_btn, _in_label, _in, in_row, _status, _start_btn, back]:
		_lobby_box.add_child(c)

func _show_page(p: Page) -> void:
	_page = p
	_menu_box.visible = p == Page.MENU
	_lobby_box.visible = p != Page.MENU
	_start_btn.visible = p == Page.HOST
	if p == Page.MENU:
		_title.text = tr("TD Rogue")
		return
	_title.text = tr("Koop hosten") if p == Page.HOST else tr("Koop beitreten")
	_out.text = ""
	_in.text = ""
	_step = 0
	_start_btn.disabled = true
	if p == Page.HOST:
		_hint.text = tr("1. Warte, bis der Einladungscode erscheint, und schicke ihn dem Mitspieler.\n2. Fuege dessen Antwortcode unten ein.\n3. Starte das Spiel.")
		_out_label.text = tr("Einladungscode (an Mitspieler schicken):")
		_in_label.text = tr("Antwortcode des Mitspielers:")
		_in_btn.text = tr("Verbinden")
	else:
		_hint.text = tr("1. Fuege den Einladungscode des Hosts ein.\n2. Schicke den erzeugten Antwortcode zurueck.\n3. Der Host startet das Spiel.")
		_out_label.text = tr("Antwortcode (an Host schicken):")
		_in_label.text = tr("Einladungscode des Hosts:")
		_in_btn.text = tr("Code uebernehmen")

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
		Net.transport.prepare_slot()
	else:
		_set_status(tr("Warte auf Einladungscode."))

func _on_code(_to: int, code: String) -> void:
	_out.text = code
	_set_status(tr("Code bereit: kopieren und senden.") if _page == Page.HOST else tr("Antwortcode bereit: kopieren und an den Host senden. Dann warten ..."))

func _submit_code() -> void:
	if Net.signaling == null:
		return
	var err: String = Net.signaling.submit_code(_in.text)
	if err != "":
		_set_status(err, true)
	else:
		_set_status(tr("Code uebernommen, verbinde ..."))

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

## Von main aufrufbar: Menue wieder zeigen (z.B. nach Spielende/Abbruch).
func show_menu() -> void:
	Net.shutdown()
	_show_page(Page.MENU)
	visible = true
