class_name MiniBoard
extends Control
## Mini-Ansicht eines Boards (Versus): Karte, Tuerme, Gegner, Name und Leben. Klick = Hauptansicht wechseln. Nur lesend.

signal chosen(player: int)

const SIDE := 120.0
var player := 0
var title := ""
var board: SimWorld
var selected := false
var eliminated := false

func _init() -> void:
	custom_minimum_size = Vector2(SIDE + 8, SIDE + 30)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = ""

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		chosen.emit(player)
		accept_event()
	elif event is InputEventScreenTouch and event.pressed:
		chosen.emit(player)

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var col := Color(1, 0.85, 0.3) if selected else Color(0.4, 0.45, 0.5)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.10, 0.13, 0.85))
	draw_rect(Rect2(Vector2.ZERO, size), col, false, 2.0 if selected else 1.0)
	var head := title if board == null else "%s: %d" % [title, maxi(board.lives, 0)]
	draw_string(font, Vector2(6, 15), head, HORIZONTAL_ALIGNMENT_LEFT, size.x - 8, 13, Color(1, 0.5, 0.45) if eliminated else Color.WHITE)
	if board == null:
		return
	var origin := Vector2(4, 22)
	var cell := SIDE / float(maxi(board.map.width, board.map.height))
	draw_rect(Rect2(origin, Vector2(board.map.width, board.map.height) * cell), Color(0.16, 0.2, 0.17))
	var path := board.map.path_cells()
	for c in path:
		draw_rect(Rect2(origin + Vector2(c) * cell, Vector2(cell, cell)), Color(0.3, 0.28, 0.2))
	for b in board.buildings:
		if b.alive:
			var stone := (b as Tower).mode == "stone"
			draw_rect(Rect2(origin + Vector2(b.cell) * cell, Vector2(cell, cell)), Color(0.55, 0.55, 0.6) if stone else Color(0.45, 0.8, 1.0))
	for e in board.enemies:
		if e.alive:
			var pos := origin + Vector2(float(e.x), float(e.y)) / float(Fx.ONE) * cell
			draw_circle(pos, maxf(1.6, cell * 0.45), Color(1, 0.3, 0.25))
	draw_string(font, Vector2(6, size.y - 6), "%s %d" % [tr("Gegner"), board.enemies.size()], HORIZONTAL_ALIGNMENT_LEFT, size.x - 8, 12, Color(0.85, 0.85, 0.85))
