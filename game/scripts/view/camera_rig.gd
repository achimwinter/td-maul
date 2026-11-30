class_name CameraRig
extends Camera2D
## Kamera für das große Spielfeld: Mausrad = Zoom zur Maus, mittlere Maustaste/WASD/Pfeile = Verschieben.

const MIN_ZOOM := 0.12
const MAX_ZOOM := 2.5
const PAN_SPEED := 900.0

var bounds := Rect2(0, 0, 3200, 3200)
var _dragging := false

func _ready() -> void:
	zoom = Vector2.ONE * 0.6

func focus(world_pos: Vector2, z: float) -> void:
	zoom = Vector2.ONE * z
	position = world_pos

func _process(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): dir.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): dir.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): dir.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): dir.y += 1
	if dir != Vector2.ZERO:
		position += dir.normalized() * PAN_SPEED * delta / zoom.x
	position = position.clamp(bounds.position, bounds.end)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(1.15)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(1.0 / 1.15)
	elif event is InputEventMouseMotion and _dragging:
		position -= (event as InputEventMouseMotion).relative / zoom.x
	elif event is InputEventMagnifyGesture:
		_zoom_at((event as InputEventMagnifyGesture).factor)

func _zoom_at(factor: float) -> void:
	var before := get_global_mouse_position()
	var z := clampf(zoom.x * factor, MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2.ONE * z
	position += before - get_global_mouse_position()  # Punkt unter der Maus bleibt fix
