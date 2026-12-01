class_name CameraRig
extends Camera2D
## Kamera für das große Spielfeld: Mausrad = Zoom zur Maus, mittlere Maustaste/WASD/Pfeile = Verschieben.
## Touch: ein Finger ziehen = Verschieben, zwei Finger = Zoom (+ Verschieben am Mittelpunkt).

const MIN_ZOOM := 0.12
const MAX_ZOOM := 2.5
const PAN_SPEED := 900.0

var bounds := Rect2(0, 0, 3200, 3200)
const TAP_SLOP := 14.0   ## Pixel Bewegung, ab der ein Touch als Ziehen statt Antippen gilt

var touch_moved := false     ## seit dem letzten Fingerdruck gezogen/gezoomt (main platziert dann nicht)
var _dragging := false
var _shake := 0.0   ## 0..1, klingt in ~0.4 s ab (nur Darstellung)

## Dezenter Kamera-Shake (z.B. Basistreffer). Respektiert Settings screen_shake / reduce_effects.
func add_shake(strength: float) -> void:
	if not Settings.get_value("screen_shake") or Settings.get_value("reduce_effects"):
		return
	_shake = minf(1.0, maxf(_shake, strength))
var _touches := {}           ## Finger-Index -> Bildschirmposition
var _touch_travel := 0.0

func _ready() -> void:
	zoom = Vector2.ONE * 0.6

func focus(world_pos: Vector2, z: float) -> void:
	zoom = Vector2.ONE * z
	position = world_pos

## Zeigt `rect` ganz im Bild, abzüglich Rand oben/unten (HUD-Leisten); Karte zentriert im freien Bereich.
func fit(rect: Rect2, top := 0.0, bottom := 0.0) -> void:
	var vp := get_viewport_rect().size
	var avail := Vector2(maxf(vp.x, 100.0), maxf(vp.y - top - bottom, 100.0))
	var z := clampf(minf(avail.x / rect.size.x, avail.y / rect.size.y) * 0.96, MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2.ONE * z
	position = rect.get_center() + Vector2(0.0, (bottom - top) * 0.5 / z)

func _process(delta: float) -> void:
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 2.5)
		offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake * 6.0 / zoom.x
	elif offset != Vector2.ZERO:
		offset = Vector2.ZERO
	var dir := Vector2.ZERO
	var keys_ok := not OverlayPanel.any_open()   # Pfeiltasten gehoeren dem Overlay (Slider, Auswahl)
	if keys_ok and (Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)): dir.x -= 1
	if keys_ok and (Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)): dir.x += 1
	if keys_ok and (Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)): dir.y -= 1
	if keys_ok and (Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)): dir.y += 1
	if dir != Vector2.ZERO:
		position += dir.normalized() * PAN_SPEED * delta / zoom.x
	position = position.clamp(bounds.position, bounds.end)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _touches.is_empty():
				touch_moved = false
				_touch_travel = 0.0
			_touches[st.index] = st.position
			if _touches.size() > 1:
				touch_moved = true
		else:
			_touches.erase(st.index)
		return
	if event is InputEventScreenDrag:
		_touch_drag(event as InputEventScreenDrag)
		return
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

func _touch_drag(d: InputEventScreenDrag) -> void:
	var old: Vector2 = _touches.get(d.index, d.position)
	if _touches.size() >= 2 and _touches.has(d.index):
		var other_key := -1
		for k in _touches:
			if k != d.index:
				other_key = k
		var other: Vector2 = _touches[other_key]
		var d0 := old.distance_to(other)
		var d1 := d.position.distance_to(other)
		var c0 := (old + other) * 0.5
		var c1 := (d.position + other) * 0.5
		if d0 > 1.0:
			_zoom_screen(d1 / d0, c1)
		position -= (c1 - c0) / zoom.x
		touch_moved = true
	elif _touches.size() == 1:
		_touch_travel += d.relative.length()
		if _touch_travel > TAP_SLOP:
			touch_moved = true
			position -= d.relative / zoom.x
	_touches[d.index] = d.position

## Zoom um einen Bildschirmpunkt (Punkt unter dem Finger bleibt fix); reine Mathe ohne Canvas-Transform.
func _zoom_screen(factor: float, screen_pos: Vector2) -> void:
	var half := get_viewport_rect().size * 0.5
	var before := position + (screen_pos - half) / zoom.x
	zoom = Vector2.ONE * clampf(zoom.x * factor, MIN_ZOOM, MAX_ZOOM)
	position = before - (screen_pos - half) / zoom.x
