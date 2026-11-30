class_name NetOverlay
extends CanvasLayer
## Statusanzeige im Koop-Spiel: Warten auf Mitspieler (mit Namen), Resync, Verbindungsabbruch,
## Desync. Liest nur die LockstepSession und bietet immer einen Rueckweg ins Menue.
## Nach Game Over (Phase.ENDED) zeigt es nichts mehr, damit der Game-Over-Screen sichtbar bleibt.

signal leave_requested

var _banner: PanelContainer
var _banner_label: Label
var _panel: PanelContainer
var _msg: Label
var _session: LockstepSession
var _fatal := ""

func _init() -> void:
	layer = 15

func _ready() -> void:
	_banner = PanelContainer.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.offset_top = 60
	add_child(_banner)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	_banner.add_child(hb)
	_banner_label = Label.new()
	_banner_label.add_theme_font_size_override("font_size", 20)
	_banner_label.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	hb.add_child(_banner_label)
	var leave := Button.new()
	leave.text = tr("Zurueck zum Menue")
	leave.pressed.connect(func(): leave_requested.emit())
	hb.add_child(leave)
	_banner.visible = false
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
	s.peer_lost.connect(func(_p: int):
		if s.phase != LockstepSession.Phase.ENDED and not (s.world != null and s.world.is_lost()):
			_show(tr("Ein Mitspieler hat die Verbindung verloren. Das Spiel ist pausiert.")))

func unbind() -> void:
	_session = null
	_panel.visible = false
	_banner.visible = false

func _show(text: String) -> void:
	_fatal = text
	_msg.text = text
	_panel.visible = true

func _player_name(p: int) -> String:
	return tr("Host") if p == 0 else tr("Spieler %d") % (p + 1)

func _process(_delta: float) -> void:
	if _session == null:
		_banner.visible = false
		return
	var over := _session.phase == LockstepSession.Phase.ENDED or (_session.world != null and _session.world.is_lost())
	if over:
		_banner.visible = false
		_panel.visible = false   # Game-Over-Screen darf nicht ueberlagert werden
		return
	if _panel.visible or _fatal != "":
		_banner.visible = false
		return
	if _session.phase == LockstepSession.Phase.RESYNC:
		_banner_label.text = tr("Synchronisiere mit dem Host ...")
		_banner.visible = true
	elif _session.is_waiting():
		var names := _session.waiting_for().map(func(p): return _player_name(p))
		_banner_label.text = tr("Warte auf %s ...") % ", ".join(names)
		_banner.visible = true
	else:
		_banner.visible = false
