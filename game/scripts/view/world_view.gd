class_name WorldView
extends Node2D
## Zeichnet die Sim (nur lesend). Fixed-Point -> Pixel passiert ausschließlich hier (ADR-0005).
## Platzhalter-Grafik, prozedural; echte Texturen folgen in M5.

const TILE := 32.0

var runner: LevelRunner
var hover_cell := Vector2i(-1, -1)
var ghost_item := ""            ## Shop-Gegenstand, der gerade platziert wird
var selected_id := 0            ## ausgewähltes Gebäude

var _tex: ImageTexture
var _effects: Array = []        ## {from, to, radius, ttl}
var _t := 0.0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func setup(p_runner: LevelRunner) -> void:
	runner = p_runner
	runner.world_created.connect(_bake_map)
	if runner.world != null:
		_bake_map()

func cell_at(world_pos: Vector2) -> Vector2i:
	return Vector2i(floori(world_pos.x / TILE), floori(world_pos.y / TILE))

func map_rect() -> Rect2:
	var m := runner.world.map
	return Rect2(0, 0, m.width * TILE, m.height * TILE)

func fx_to_px(v: int) -> float:
	return Fx.to_float(v) * TILE

func _bake_map() -> void:
	var m := runner.world.map
	var img := Image.create(m.width, m.height, false, Image.FORMAT_RGBA8)
	for y in m.height:
		for x in m.width:
			var n := ((x * 73856093) ^ (y * 19349663)) & 15
			var g := 0.42 + n * 0.006
			var col := Color(0.20 + n * 0.004, g, 0.22, 1.0)
			if m.is_road(Vector2i(x, y)):
				var r := 0.60 + n * 0.005
				col = Color(r, r * 0.80, r * 0.55, 1.0)
			elif Vector2i(x, y) == m.base:
				col = Color(0.35, 0.30, 0.28, 1.0)
			img.set_pixel(x, y, col)
	_tex = ImageTexture.create_from_image(img)
	_effects.clear()

func _process(delta: float) -> void:
	_t += delta
	if runner == null or runner.world == null:
		return
	var w := runner.world
	for id in runner.shots:
		var tw := w.get_entity(id) as Tower
		if tw != null:
			var radius := fx_to_px(tw.radius_fx) if tw.mode == "area" else 0.0
			_effects.append({"from": Vector2(fx_to_px(tw.x), fx_to_px(tw.y)),
				"to": Vector2(fx_to_px(tw.last_target.x), fx_to_px(tw.last_target.y)),
				"radius": radius, "ttl": 0.14, "area": tw.mode == "area"})
	runner.shots.clear()
	for e in _effects:
		e["ttl"] -= delta
	_effects = _effects.filter(func(e): return e["ttl"] > 0.0)
	queue_redraw()

func _visible_rect() -> Rect2:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return map_rect()
	var size := get_viewport_rect().size / cam.zoom
	return Rect2(cam.get_screen_center_position() - size * 0.5, size).grow(TILE * 2)

func _draw() -> void:
	if runner == null or runner.world == null or _tex == null:
		return
	var w := runner.world
	var vis := _visible_rect()
	var mr := map_rect()
	draw_rect(mr.grow(40), Color(0.08, 0.10, 0.12))
	draw_texture_rect(_tex, mr, false)
	_draw_grid(vis)
	_draw_base(w)
	for e in w.entities:
		if e is Building:
			var p := Vector2(fx_to_px(e.x), fx_to_px(e.y))
			if vis.has_point(p):
				_draw_building(e, p, e.id == selected_id)
	for e in w.entities:
		if e is Enemy:
			var p := Vector2(fx_to_px(e.x), fx_to_px(e.y))
			if vis.has_point(p):
				_draw_enemy(e, p)
	for fx in _effects:
		var a: float = fx["ttl"] / 0.14
		if fx["area"]:
			draw_circle(fx["to"], fx["radius"], Color(1.0, 0.6, 0.2, 0.30 * a))
			draw_arc(fx["to"], fx["radius"], 0.0, TAU, 32, Color(1.0, 0.7, 0.3, 0.8 * a), 2.0)
		else:
			draw_line(fx["from"], fx["to"], Color(0.7, 0.9, 1.0, a), 3.0)
	_draw_ghost(w)

func _draw_grid(vis: Rect2) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null or cam.zoom.x < 0.7:
		return
	var m := runner.world.map
	var c := Color(0, 0, 0, 0.10)
	var x0 := maxi(0, floori(vis.position.x / TILE))
	var x1 := mini(m.width, ceili(vis.end.x / TILE))
	var y0 := maxi(0, floori(vis.position.y / TILE))
	var y1 := mini(m.height, ceili(vis.end.y / TILE))
	for x in range(x0, x1 + 1):
		draw_line(Vector2(x * TILE, y0 * TILE), Vector2(x * TILE, y1 * TILE), c, 1.0)
	for y in range(y0, y1 + 1):
		draw_line(Vector2(x0 * TILE, y * TILE), Vector2(x1 * TILE, y * TILE), c, 1.0)

func _cell_rect(c: Vector2i) -> Rect2:
	return Rect2(Vector2(c) * TILE, Vector2(TILE, TILE))

func _draw_base(w: SimWorld) -> void:
	var r := _cell_rect(w.map.base).grow(TILE * 0.35)
	draw_rect(r, Color(0.20, 0.22, 0.30))
	draw_rect(r.grow(-4), Color(0.30, 0.45, 0.80))
	draw_rect(r.grow(-12), Color(0.85, 0.85, 0.95))
	var hp_ratio := clampf(float(w.base_hp) / float(w.rules["base_hp"]), 0.0, 1.0)
	var bar := Rect2(r.position + Vector2(0, -10), Vector2(r.size.x, 6))
	draw_rect(bar, Color(0, 0, 0, 0.7))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * hp_ratio, bar.size.y)), Color(0.3, 0.9, 0.4))

func _draw_enemy(e: Enemy, p: Vector2) -> void:
	var ratio := clampf(float(e.hp) / float(maxi(e.max_hp, 1)), 0.0, 1.0)
	var bob := sin(_t * 8.0 + e.id) * 1.2
	draw_circle(p + Vector2(0, 5), 8.0, Color(0, 0, 0, 0.25))
	draw_circle(p + Vector2(0, bob), 8.0, Color(0.55 + 0.4 * (1.0 - ratio), 0.12, 0.15))
	draw_circle(p + Vector2(-3, -2 + bob), 1.8, Color.WHITE)
	draw_circle(p + Vector2(3, -2 + bob), 1.8, Color.WHITE)
	if ratio < 1.0:
		draw_rect(Rect2(p + Vector2(-9, -15), Vector2(18, 3)), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(p + Vector2(-9, -15), Vector2(18 * ratio, 3)), Color(0.4, 0.95, 0.4))

func _draw_building(b: Building, p: Vector2, selected: bool) -> void:
	var half := TILE * 0.42
	var body := Rect2(p - Vector2(half, half), Vector2(half * 2, half * 2))
	draw_rect(body.grow(2), Color(0, 0, 0, 0.35))
	if b is Tower:
		var t := b as Tower
		var col := Color(0.25, 0.50, 0.90) if t.mode == "single" else Color(0.92, 0.50, 0.15)
		draw_rect(body, col.darkened(0.35))
		draw_rect(body.grow(-3), col)
		if t.mode == "single":
			draw_circle(p, 5.0, Color(0.1, 0.15, 0.3))
			draw_line(p, p + Vector2(0, -half), Color(0.1, 0.15, 0.3), 4.0)
		else:
			draw_circle(p, 8.0, Color(0.3, 0.12, 0.0))
			draw_circle(p, 4.0, Color(1.0, 0.8, 0.4))
	else:
		var u := b as Utility
		var col := Color(0.95, 0.80, 0.20) if u.produces == "gold" else Color(0.70, 0.40, 0.95)
		draw_rect(body, col.darkened(0.4))
		draw_circle(p, half * 0.8, col)
		draw_circle(p, half * 0.45, col.lightened(0.35))
	if b.level > 0:
		for i in mini(b.level, 8):
			draw_circle(p + Vector2(-half + 4 + i * 5, half - 3), 1.8, Color(1, 1, 0.5))
	if selected:
		draw_rect(body.grow(4), Color(1, 1, 1, 0.9), false, 2.0)
		if b is Tower:
			var t := b as Tower
			draw_arc(p, fx_to_px(t.range_fx), 0.0, TAU, 64, Color(1, 1, 1, 0.55), 2.0)

func _draw_ghost(w: SimWorld) -> void:
	if ghost_item == "" or not w.shop_defs.has(ghost_item) or not w.map.in_bounds(hover_cell):
		return
	var def: Dictionary = w.shop_defs[ghost_item]
	var ok := w.can_build_at(hover_cell) and w.gold >= w.price_of(ghost_item)
	var r := _cell_rect(hover_cell)
	draw_rect(r, Color(0.2, 1.0, 0.3, 0.45) if ok else Color(1.0, 0.2, 0.2, 0.45))
	if def["kind"] == "tower":
		var c := r.get_center()
		draw_arc(c, fx_to_px(def["range"]), 0.0, TAU, 64, Color(1, 1, 1, 0.7), 2.0)
