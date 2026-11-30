class_name NetOverlay
extends CanvasLayer
## Statusanzeige im Koop-Spiel: Warten auf Mitspieler, Resync, Verbindungsabbruch, Desync.
## Liest nur die LockstepSession (Signale/Status) und bietet "Zurueck zum Menue".

signal leave_requested

var _banner: Label
var _panel: PanelContainer
var _msg: Label
var _session: LockstepSession
var _fatal := ""

func _init() -> void:
	layer = 15

func _ready() -> void:
	_banner = Label.new()
	_banner.add_theme_font_size_override("font_size", 20)
	_banner.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 60
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_banner)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_panel)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(420, 0)
	vb.add_theme_constant_override("separation", 12)
	_panel.add_child(vb)
	_msg = Label.new()
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg.add_theme_font_size_override("font_size", 20)
	vb.add_child(_msg)
	var b := Button.new()
	b.text = tr("Zurueck zum Menue")
	b.pressed.connect(func(): leave_requested.emit())
	vb.add_child(b)
	_panel.visible = false

func bind(s: LockstepSession) -> void:
	_session = s
	_fatal = ""
	_panel.visible = false
	s.failed.connect(func(t: String): _show(t))
	s.peer_lost.connect(func(_p: int): _show(tr("Ein Mitspieler hat die Verbindung verloren. Das Spiel ist pausiert.")))

func unbind() -> void:
	_session = null
	_panel.visible = false
	_banner.text = ""

func _show(text: String) -> void:
	_fatal = text
	_msg.text = text
	_panel.visible = true

func _process(_delta: float) -> void:
	if _session == null or _fatal != "":
		_banner.text = ""
		return
	if _session.phase == LockstepSession.Phase.RESYNC:
		_banner.text = tr("Synchronisiere mit dem Host ...")
	elif _session.is_waiting():
		_banner.text = tr("Warte auf Mitspieler ...")
	else:
		_banner.text = ""
