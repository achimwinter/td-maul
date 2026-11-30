class_name WorldView
extends Node2D
## Zeichnet die Sim (nur lesend). Fixed-Point -> Pixel passiert ausschließlich hier (ADR-0005).
## Boden: TerrainView (TileMapLayer). Gebäude/Gegner: Sprites aus dem Atlas (docs/ART.md), nach y sortiert.
## Effekte: additive FX-Ebene, CPUParticles2D (ParticleFx), Vignette + Tageszeit (Shader).

const TILE := 32.0
const BOLT_TTL := 0.12
const EXPLOSION_TTL := 0.36
const SPARK_TTL := 0.22

var runner: LevelRunner
var hover_cell := Vector2i(-1, -1)
var ghost_item := ""            ## Shop-Gegenstand, der gerade platziert wird
var selected_id := 0            ## ausgewähltes Gebäude

var _terrain: TerrainView
var _fx: Node2D                 ## additive Ebene (Blitze, Glühen)
var _particles: ParticleFx
var _vignette: ColorRect
var _effects: Array = []        ## {type, from, to, pos, radius, age, ttl}
var _glows: Array = []          ## pro Frame: {pos, color, scale}
var _t := 0.0
var _track := {}                ## Gegner-id -> {pos, hp, idx, len, scale}
var _flash := {}                ## Gegner-id -> Restzeit Treffer-Blitz
var _pop := {}                  ## Gebäude-id -> Restzeit "Ertrag"-Hüpfer
var _last_cd := {}              ## Gebäude-id -> letzter Cooldown-Zähler (zur Ertrags-Erkennung)
var _aim := {}                  ## Turm-id -> Blickwinkel
var _recoil := {}               ## Turm-id -> Rückstoß 0..1
var _base_hp_last := -1
var _base_hit := 0.0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_terrain = TerrainView.new()
	_terrain.z_index = -10   # Kinder zeichnen sonst nach dem eigenen _draw
	add_child(_terrain)
	_fx = Node2D.new()
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_fx.material = add_mat
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	_particles = ParticleFx.new()
	add_child(_particles)
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = load("res://assets/shaders/vignette.gdshader")
	_vignette.material = sm
	layer.add_child(_vignette)

func setup(p_runner: LevelRunner) -> void:
	runner = p_runner
	runner.world_created.connect(_on_world_created)
	if runner.world != null:
		_on_world_created()

func cell_at(world_pos: Vector2) -> Vector2i:
	return Vector2i(floori(world_pos.x / TILE), floori(world_pos.y / TILE))

func map_rect() -> Rect2:
	var m := runner.world.map
	return Rect2(0, 0, m.width * TILE, m.height * TILE)

func fx_to_px(v: int) -> float:
	return Fx.to_float(v) * TILE

func _on_world_created() -> void:
	_effects.clear()
	_track.clear()
	_flash.clear()
	_pop.clear()
	_last_cd.clear()
	_aim.clear()
	_recoil.clear()
	_base_hp_last = -1
	_terrain.build(runner.world.map)

func _ent_pos(e) -> Vector2:
	return Vector2(fx_to_px(e.x), fx_to_px(e.y))

# --- Update ------------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	if runner == null or runner.world == null:
		return
	var w := runner.world
	var vis := _visible_rect()
	_consume_shots(w, vis)
	_watch_enemies(w, vis, delta)
	_watch_buildings(w, vis, delta)
	if _base_hp_last >= 0 and w.base_hp < _base_hp_last:
		_base_hit = 0.35
	_base_hp_last = w.base_hp
	_base_hit = maxf(0.0, _base_hit - delta)
	for e in _effects:
		e["age"] += delta
	_effects = _effects.filter(func(e): return e["age"] < e["ttl"])
	var period := 4800.0   # Ticks pro Tag/Nacht-Zyklus (4 min)
	var v := 0.5 - 0.5 * cos(float(w.tick) * TAU / period)
	(_vignette.material as ShaderMaterial).set_shader_parameter("night", smoothstep(0.5, 1.0, v) * 0.75)
	queue_redraw()
	_fx.queue_redraw()

func _consume_shots(w: SimWorld, vis: Rect2) -> void:
	for id in runner.shots:
		var tw := w.get_entity(id) as Tower
		if tw == null:
			continue
		var from := _ent_pos(tw)
		var to := Vector2(fx_to_px(tw.last_target.x), fx_to_px(tw.last_target.y))
		var dir := to - from
		if dir.length() > 1.0:
			_aim[id] = dir.angle()
		_recoil[id] = 1.0
		var on_screen := vis.has_point(from) or vis.has_point(to)
		if tw.mode == "area":
			var r := fx_to_px(tw.radius_fx)
			_effects.append({"type": "explosion", "pos": to, "radius": r, "age": 0.0, "ttl": EXPLOSION_TTL})
			if on_screen:
				_particles.burst("spark", to)
				_particles.burst("smoke", to, Color(1, 1, 1, 0.8))
		else:
			var tip := from + Vector2(0, -17) + Vector2.from_angle(_aim.get(id, -PI * 0.5)) * 14.0
			_effects.append({"type": "bolt", "from": tip, "to": to, "age": 0.0, "ttl": BOLT_TTL})
			_effects.append({"type": "spark", "pos": to, "age": 0.0, "ttl": SPARK_TTL})
	runner.shots.clear()

## Treffer (HP gesunken) und Tod/Ankunft (Gegner verschwunden) erkennen, rein aus dem Sim-Zustand.
func _watch_enemies(w: SimWorld, vis: Rect2, delta: float) -> void:
	var cur := {}
	for e in w.entities:
		if e is Enemy and e.alive:
			var en := e as Enemy
			cur[en.id] = true
			var p := _ent_pos(en)
			var tr: Dictionary = _track.get(en.id, {})
			if not tr.is_empty() and en.hp < tr["hp"]:
				_flash[en.id] = 0.1
			var ratio := float(maxi(en.max_hp, 1)) / 10.0
			_track[en.id] = {"pos": p, "hp": en.hp, "idx": en.idx, "len": en.road.size(),
				"scale": clampf(1.0 + 0.09 * log(maxf(ratio, 1.0)) / log(2.0), 1.0, 1.7)}
	for id in _track.keys():
		if not cur.has(id):
			var tr: Dictionary = _track[id]
			_track.erase(id)
			_flash.erase(id)
			if tr["idx"] < tr["len"] - 3 and vis.has_point(tr["pos"]):   # besiegt, nicht angekommen
				_effects.append({"type": "spark", "pos": tr["pos"], "age": 0.0, "ttl": SPARK_TTL})
				_particles.burst("coin", tr["pos"] + Vector2(0, -8))
				_particles.burst("exp", tr["pos"] + Vector2(6, -10))
	for id in _flash.keys():
		_flash[id] -= delta
		if _flash[id] <= 0.0:
			_flash.erase(id)

func _watch_buildings(w: SimWorld, vis: Rect2, delta: float) -> void:
	for e in w.entities:
		if e is Utility:
			var u := e as Utility
			var cd: int = u._cd_left
			var prev: int = _last_cd.get(u.id, -1)
			if prev >= 0 and cd > prev:   # Cooldown wurde neu gestartet -> Ertrag
				_pop[u.id] = 0.3
				var p := _ent_pos(u)
				if vis.has_point(p):
					_particles.burst("coin" if u.produces == "gold" else "exp", p + Vector2(0, -18))
			_last_cd[u.id] = cd
	for id in _pop.keys():
		_pop[id] -= delta
		if _pop[id] <= 0.0:
			_pop.erase(id)
	for id in _recoil.keys():
		_recoil[id] = maxf(0.0, _recoil[id] - delta * 7.0)

func _visible_rect() -> Rect2:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return map_rect()
	var size := get_viewport_rect().size / cam.zoom
	return Rect2(cam.get_screen_center_position() - size * 0.5, size).grow(TILE * 2)

# --- Zeichnen ----------------------------------------------------------------

## Sprite aus dem Atlas, zentriert, optional gedreht/skaliert/gespiegelt.
func _spr(name: String, center: Vector2, scale := Vector2.ONE, color := Color.WHITE, rot := 0.0) -> void:
	var r := Art.region(name)
	draw_set_transform(center, rot, scale)
	draw_texture_rect_region(Art.atlas(), Rect2(-r.size * 0.5, r.size), r, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw() -> void:
	if runner == null or runner.world == null:
		return
	var w := runner.world
	var vis := _visible_rect()
	_glows.clear()
	_draw_grid_hint(vis)
	_draw_base(w)
	var items: Array = []
	for e in w.entities:
		if not e.alive:
			continue
		if e is Building or e is Enemy:
			var p := _ent_pos(e)
			if vis.has_point(p):
				items.append([p.y, e, p])
	items.sort_custom(func(a, b): return a[0] < b[0])
	for it in items:
		if it[1] is Building:
			_draw_building(it[1], it[2], it[1].id == selected_id)
		else:
			_draw_enemy(it[1], it[2])
	_draw_ghost(w)

func _draw_grid_hint(vis: Rect2) -> void:
	if ghost_item == "":
		return
	var cam := get_viewport().get_camera_2d()
	if cam == null or cam.zoom.x < 0.6:
		return
	var m := runner.world.map
	var c := Color(1, 1, 1, 0.10)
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
	var c := _cell_rect(w.map.base).get_center()
	var shake := Vector2(sin(_t * 70.0) * 2.0, 0.0) * (_base_hit / 0.35)
	var tint := Color(1, 1, 1).lerp(Color(1.0, 0.45, 0.45), clampf(_base_hit / 0.35, 0.0, 1.0))
	var k := 0.8
	var center := c + Vector2(0, -4) + shake
	_spr("base/castle", center, Vector2(k, k), tint)
	var apex := center + Vector2(0, -36 * k) + Vector2(5, 0)
	_spr("base/flag/%d" % (int(_t * 6.0) % 4), apex + Vector2(5, 1), Vector2(0.9, 0.9))
	var hp_ratio := clampf(float(w.base_hp) / float(w.rules["base_hp"]), 0.0, 1.0)
	_draw_bar(c + Vector2(0, -46), 40.0, hp_ratio, Color(0.36, 0.82, 0.42) if hp_ratio > 0.35 else Color(0.9, 0.3, 0.3))
	var hs := Art.region("icon/heart")
	draw_texture_rect_region(Art.atlas(), Rect2(c + Vector2(-28, -53), hs.size * 0.6), hs)

func _draw_bar(center: Vector2, width: float, ratio: float, col: Color, h := 5.0) -> void:
	var r := Rect2(center - Vector2(width * 0.5, h * 0.5), Vector2(width, h))
	draw_rect(r.grow(1.0), Color(0.11, 0.09, 0.13, 0.85))
	draw_rect(Rect2(r.position, Vector2(r.size.x * ratio, r.size.y)), col)
	draw_rect(Rect2(r.position, Vector2(r.size.x * ratio, r.size.y * 0.4)), Color(1, 1, 1, 0.25))

func _draw_enemy(e: Enemy, p: Vector2) -> void:
	var tr: Dictionary = _track.get(e.id, {})
	var sc: float = tr.get("scale", 1.0)
	var frame := int(_t * 9.0 + e.id) % 4
	var hopping := absf(sin(_t * 9.0 * PI * 0.25 * 2.0 + e.id))
	var flipped := false
	if e.idx + 1 < e.road.size():
		var dx: int = e.road[e.idx + 1].x - e.road[e.idx].x
		flipped = dx < 0
	var variant := e.id % 3
	_spr("fx/shadow", p + Vector2(0, 7 * sc), Vector2(0.55 * sc, 0.55 * sc))
	var name := "enemy/flash/%d" % frame if _flash.has(e.id) else "enemy/%d/%d" % [variant, frame]
	var body := p + Vector2(0, -3 * sc - hopping * 0.8)
	_spr(name, body, Vector2((-1.0 if flipped else 1.0) * sc, sc))
	if e.hp < e.max_hp:
		_draw_bar(p + Vector2(0, -17 * sc), 18.0, clampf(float(e.hp) / float(maxi(e.max_hp, 1)), 0.0, 1.0),
			Color(0.45, 0.9, 0.45), 3.0)

func _draw_building(b: Building, p: Vector2, selected: bool) -> void:
	var tier := Art.tier(b.level)
	var pop: float = _pop.get(b.id, 0.0) / 0.3
	var sx := 1.0 + 0.06 * pop
	var sy := 1.0 - 0.06 * pop + 0.012 * sin(_t * 2.0 + b.id)
	_spr("fx/shadow", p + Vector2(0, 12), Vector2(1.2, 1.1))
	var sprite_center := p + Vector2(0, -8 + 8 * (1.0 - sy))
	_spr("building/%s/%d" % [b.def_id, tier], sprite_center, Vector2(sx, sy))
	if b is Tower:
		var t := b as Tower
		var rc: float = _recoil.get(b.id, 0.0)
		if t.mode == "single":
			var ang: float = _aim.get(b.id, -PI * 0.5)
			var hp := p + Vector2(0, -17) - Vector2.from_angle(ang) * (2.5 * rc)
			_spr("head/single/%d" % tier, hp, Vector2.ONE, Color.WHITE, ang)
		else:
			var bob := sin(_t * 2.5 + b.id) * 1.2
			var s := 1.0 + 0.22 * rc
			var hp := p + Vector2(0, -21 + bob)
			_spr("head/area/%d" % tier, hp, Vector2(s, s))
			_glows.append({"pos": hp, "color": Color(1.0, 0.55, 0.2, 0.55 + 0.3 * rc), "scale": 0.9 + 0.5 * rc})
	else:
		var u := b as Utility
		if u.produces == "exp":
			var cy := p + Vector2(0, -22)
			_glows.append({"pos": cy, "color": Color(0.7, 0.4, 1.0, 0.45 + 0.15 * sin(_t * 3.0 + b.id) + 0.3 * pop), "scale": 1.0 + 0.3 * tier})
		elif tier >= 3:
			_glows.append({"pos": p + Vector2(0, -22), "color": Color(1.0, 0.85, 0.3, 0.3), "scale": 1.0})
	for i in mini(b.level, 8):   # Stufenpunkte
		var q := p + Vector2(-13 + i * 3.6, 15)
		draw_circle(q, 1.7, Color(0.11, 0.09, 0.13))
		draw_circle(q, 1.1, Color(1.0, 0.9, 0.35))
	if selected:
		var pulse := 0.5 + 0.5 * sin(_t * 4.0)
		draw_rect(Rect2(p - Vector2(TILE, TILE) * 0.5, Vector2(TILE, TILE)).grow(2), Color(1, 1, 1, 0.55 + 0.35 * pulse), false, 2.0)
		if b is Tower:
			var r := fx_to_px((b as Tower).range_fx)
			draw_circle(p, r, Color(1, 1, 1, 0.06))
			draw_arc(p, r, 0.0, TAU, 72, Color(1, 1, 1, 0.5), 2.0, true)

func _draw_ghost(w: SimWorld) -> void:
	if ghost_item == "" or not w.shop_defs.has(ghost_item) or not w.map.in_bounds(hover_cell):
		return
	var def: Dictionary = w.shop_defs[ghost_item]
	var ok := w.can_build_at(hover_cell) and w.gold >= w.price_of(ghost_item)
	var r := _cell_rect(hover_cell)
	var col := Color(0.35, 1.0, 0.45) if ok else Color(1.0, 0.3, 0.3)
	draw_rect(r, Color(col.r, col.g, col.b, 0.32))
	draw_rect(r, Color(col.r, col.g, col.b, 0.9), false, 2.0)
	var c := r.get_center()
	_spr("building/%s/0" % ghost_item, c + Vector2(0, -8), Vector2.ONE, Color(1, 1, 1, 0.7) if ok else Color(1, 0.6, 0.6, 0.7))
	if def["kind"] == "tower":
		draw_circle(c, fx_to_px(def["range"]), Color(1, 1, 1, 0.06))
		draw_arc(c, fx_to_px(def["range"]), 0.0, TAU, 72, Color(1, 1, 1, 0.65), 2.0, true)

## Additive Ebene: Blitze, Glühen, Explosionskern.
func _draw_fx() -> void:
	if runner == null or runner.world == null:
		return
	var atlas := Art.atlas()
	var glow := Art.region("fx/glow")
	for g in _glows:
		var s: float = g["scale"] * 1.1
		_fx.draw_texture_rect_region(atlas, Rect2(g["pos"] - glow.size * 0.5 * s, glow.size * s), glow, g["color"])
	for e in _effects:
		var a: float = 1.0 - float(e["age"]) / float(e["ttl"])
		match e["type"]:
			"bolt":
				_fx.draw_line(e["from"], e["to"], Color(0.45, 0.7, 1.0, 0.45 * a), 7.0, true)
				_fx.draw_line(e["from"], e["to"], Color(0.85, 0.95, 1.0, a), 2.2, true)
				_fx.draw_texture_rect_region(atlas, Rect2(e["from"] - glow.size * 0.3, glow.size * 0.6), glow, Color(0.6, 0.8, 1.0, a))
			"spark":
				var f := mini(3, int(float(e["age"]) / float(e["ttl"]) * 4.0))
				var r := Art.region("fx/spark/%d" % f)
				_fx.draw_texture_rect_region(atlas, Rect2(e["pos"] - r.size * 0.5, r.size), r, Color(1, 1, 1, 1.0))
			"explosion":
				var f := mini(5, int(float(e["age"]) / float(e["ttl"]) * 6.0))
				var r := Art.region("fx/explosion/%d" % f)
				var s: float = maxf(0.6, float(e["radius"]) / 30.0)
				_fx.draw_texture_rect_region(atlas, Rect2(e["pos"] - r.size * 0.5 * s, r.size * s), r, Color(1, 1, 1, 0.9))
