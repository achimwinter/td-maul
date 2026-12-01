class_name OverlayPanel
extends CanvasLayer
## Wiederverwendbares modales Overlay (abgedunkelter Hintergrund, zentriertes Panel, Titel, Inhalt).
## Esc schliesst es (konsumiert die Eingabe, damit main nicht zusaetzlich reagiert).
## Haelt keinen Spielzustand.

signal closed

static var _stack: Array = []   ## geoeffnete Overlays; nur das oberste reagiert auf Esc

var content: VBoxContainer
var _title: Label
var _dim: ColorRect
var _panel: PanelContainer

func _init(p_layer := 30) -> void:
	layer = p_layer
	visible = false

func _ready() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.6)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.theme = UiTheme.get_theme()
	add_child(_dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.add_child(cc)
	_panel = PanelContainer.new()
	_panel.theme_type_variation = "PanelAccent"
	cc.add_child(_panel)
	content = VBoxContainer.new()
	content.custom_minimum_size = Vector2(min_width(), 0)
	content.add_theme_constant_override("separation", 10)
	_panel.add_child(content)
	_title = Label.new()
	_title.theme_type_variation = "Title"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(_title)
	build()

## Von Unterklassen ueberschrieben: Breite und Inhalt.
func min_width() -> float:
	return 420.0

func build() -> void:
	pass

func set_title(t: String) -> void:
	_title.text = t

static func any_open() -> bool:
	return not _stack.is_empty()

func open() -> void:
	visible = true
	_stack.erase(self)
	_stack.append(self)
	refresh()
	var b := _first_button()
	if b != null:
		b.grab_focus()

func close() -> void:
	if visible:
		visible = false
		_stack.erase(self)
		closed.emit()

func refresh() -> void:
	pass

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and content != null:
		_rebuild.call_deferred()

## Sprache gewechselt: Inhalt (ausser Titel) neu aufbauen.
func _rebuild() -> void:
	for i in range(content.get_child_count() - 1, 0, -1):
		var c := content.get_child(i)
		content.remove_child(c)
		c.queue_free()
	build()
	if visible:
		var b := _first_button()
		if b != null:
			b.grab_focus()

func _first_button() -> Button:
	for n in content.find_children("*", "BaseButton", true, false):
		if n is Button and n.visible and not n.disabled:
			return n
	return null

func _input(event: InputEvent) -> void:
	if visible and _stack.back() == self and event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()

func button(text: String, cb: Callable, variation := "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 48)
	if variation != "":
		b.theme_type_variation = variation
	b.pressed.connect(cb)
	return b
