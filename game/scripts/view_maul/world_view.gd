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
var sim_world: SimWorld:   ## die Maul-Welt des Runners (der Runner selbst kennt nur SimBase)
	get: return runner.sim as SimWorld
var hover_cell := Vector2i(-1, -1)
var ghost_item := ""            ## Shop-Gegenstand, der gerade platziert wird
var selected_id := 0            ## ausgewähltes Gebäude
var show_path := true           ## kürzesten Weg der Gegner einzeichnen
var preview: BuildPreview       ## Vorschau des Bauversuchs auf `hover_cell` (null, wenn kein Geisterbild)

var _terrain: TerrainView
var _rocks: RockLayer           ## Felsen als ein Mesh (ein Draw-Call)
var _fx: Node2D                 ## additive Ebene (Blitze, Glühen)
var _particles: ParticleFx
var _vignette: ColorRect
var _effects: Array = []        ## {type, from, to, pos, radius, age, ttl}
var _vis_ents: Array = []          ## wiederverwendete Draw-Listen (keine Allokation pro Frame)
var _vis_pos := PackedVector2Array()
var _vis_keys := PackedInt64Array()
var _scan_tick := -1
var _reduce := false            ## Settings reduce_effects (weniger Partikel, keine Popups/Ringe/Shake)
var _bld_seen := {}             ## Gebäude-id -> bekannte Upgrade-Stufe (Kauf-/Upgrade-Erkennung)
var _bld_baseline := false      ## true, sobald der erste Scan nach world_created lief
var _built := {}                ## Gebäude-id -> Restzeit der Bau-Animation
var _popup_n := 0
var _wave_seen := -1
var _lost_seen := false
const BUILD_TIME := 0.35
const POPUP_TTL := 0.9
const MAX_POPUPS := 14
var _path_px := PackedVector2Array()   ## aktueller kürzester Weg (Pixel), neu bei geänderten Hindernissen
var _path_ver := -1
var _prev_key: Array = []
var _glow_pos := PackedVector2Array()    ## pro Frame (parallele Arrays statt Dictionaries)
var _glow_col := PackedColorArray()
var _glow_scale := PackedFloat32Array()
var _t := 0.0
var _hp_seen := {}              ## Gegner-id -> letzte HP (Treffer-Erkennung)
var _flash := {}                ## Gegner-id -> Restzeit Treffer-Blitz
var _pop := {}                  ## Gebäude-id -> Restzeit "Ertrag"-Hüpfer
var _aim := {}                  ## Turm-id -> Blickwinkel
var _recoil := {}               ## Turm-id -> Rückstoß 0..1
var _lives_last := -1
var _base_hit := 0.0

## Vorberechnete Sprite-Namen (kein String-Format pro Objekt und Frame).
static var _N_BUILDING := {}    ## def_id -> PackedStringArray[tier]
static var _N_ENEMY: Array = []   ## [variante][frame]
static var _N_FLASH: PackedStringArray
static var _N_FLAG: PackedStringArray
static var _N_HEAD_SINGLE: PackedStringArray
static var _N_HEAD_AREA: PackedStringArray
## Aussehen je Gegnertyp (Tönung, Größe): Typ-Id aus rules.enemy_types -> [Color, Skalierung]
const ENEMY_LOOK := {
	"normal": [Color(1, 1, 1), 1.0], "fast": [Color(0.6, 0.85, 1.25), 0.9], "armored": [Color(0.72, 0.72, 0.85), 1.15],
	"swarm": [Color(1.1, 0.92, 0.5), 0.7], "heavy": [Color(0.8, 0.6, 0.45), 1.35], "boss": [Color(1.25, 0.5, 0.5), 1.9],
}

static func _init_names() -> void:
	if not _N_ENEMY.is_empty():
		return
	for id in ["single", "area"]:
		var a := PackedStringArray()
		for t in 4:
			a.append("building/%s/%d" % [id, t])
		_N_BUILDING[id] = a
	for v in 3:
		var a := PackedStringArray()
		for f in 4:
			a.append("enemy/%d/%d" % [v, f])
		_N_ENEMY.append(a)
	for f in 4:
		_N_FLASH.append("enemy/flash/%d" % f)
		_N_FLAG.append("base/flag/%d" % f)
	for t in 4:
		_N_HEAD_SINGLE.append("head/single/%d" % t)
		_N_HEAD_AREA.append("head/area/%d" % t)

func _ready() -> void:
	_init_names()
	_reduce = bool(Settings.get_value("reduce_effects"))
	Settings.changed.connect(func(k): if k == "reduce_effects": _reduce = bool(Settings.get_value("reduce_effects")))
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_terrain = TerrainView.new()
	_terrain.z_index = -10   # Kinder zeichnen sonst nach dem eigenen _draw
	add_child(_terrain)
	_rocks = RockLayer.new()
	_rocks.z_index = -9   # ueber dem Boden, unter allem aus _draw (Zonen, Pfad, Tuerme)
	add_child(_rocks)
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
	if sim_world != null:
		_on_world_created()

## Rotes Aufblitzen einer Kachel (abgelehnter Bauversuch).
func flash_cell(cell: Vector2i) -> void:
	_effects.append({"type": "cellflash", "pos": _cell_rect(cell).get_center(), "age": 0.0, "ttl": 0.5})

func cell_at(world_pos: Vector2) -> Vector2i:
	return Vector2i(floori(world_pos.x / TILE), floori(world_pos.y / TILE))

func map_rect() -> Rect2:
	var m := sim_world.map
	return Rect2(0, 0, m.width * TILE, m.height * TILE)

func fx_to_px(v: int) -> float:
	return Fx.to_float(v) * TILE

func _on_world_created() -> void:
	_effects.clear()
	_hp_seen.clear()
	_path_ver = -1
	_prev_key = []
	preview = null
	_scan_tick = -1
	_bld_seen.clear()
	_bld_baseline = false
	_built.clear()
	_popup_n = 0
	_wave_seen = -1
	_lost_seen = false
	_particles.clear_all()
	_flash.clear()
	_pop.clear()
	_aim.clear()
	_recoil.clear()
	_lives_last = -1
	_terrain.build(sim_world.map)
	_rocks.build(sim_world.map, TILE)

func _ent_pos(e) -> Vector2:
	return Vector2(fx_to_px(e.x), fx_to_px(e.y))

# --- Update ------------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	if runner == null or sim_world == null:
		return
	var w := sim_world
	var vis := _visible_rect()
	_update_preview(w)
	_consume_shots(w, vis)
	_consume_events(w, vis)
	_watch_enemies(w, delta)
	_watch_buildings(delta)
	_watch_state(w)
	if _lives_last >= 0 and w.lives < _lives_last:
		_base_hit = 0.35
	_lives_last = w.lives
	_base_hit = maxf(0.0, _base_hit - delta)
	var i := _effects.size() - 1
	while i >= 0:
		var fx: Dictionary = _effects[i]
		fx["age"] += delta
		if fx["age"] >= fx["ttl"]:
			if fx["type"] == "popup":
				_popup_n -= 1
			elif fx["type"] == "proj":
				_projectile_hit(fx)
			_effects.remove_at(i)
		i -= 1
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
		Audio.play(SoundMap.for_shot(tw.mode), from)
		var look: Dictionary = sim_world.shop_defs.get(tw.def_id, {})
		var col := TowerLook.tint(look).lerp(Color.WHITE, 0.35)
		var tier := mini(tw.tier, 5)   # Strahlbreite/Projektilgroesse enden bei Stufe 5 (Meisterstufen leuchten stattdessen)
		var ttl := minf(BOLT_TTL, 0.9 * float(maxi(tw.cooldown, 1)) / float(SimWorld.TICKS_PER_SECOND))   # kurze Blitze bei hoher Feuerrate
		if tw.mode == "area":
			var r := fx_to_px(tw.radius_fx)
			_effects.append({"type": "explosion", "pos": to, "radius": r, "age": 0.0, "ttl": minf(EXPLOSION_TTL, ttl * 3.0), "tint": col, "tier": tier})
			if on_screen and not _reduce:
				_particles.burst(TowerLook.hit_kind(look), to, _hit_color(look))
				_particles.burst("smoke", to, Color(1, 1, 1, 0.8))
		else:
			var tip := from + Vector2(0, TowerLook.head_dy(look)) + Vector2.from_angle(_aim.get(id, -PI * 0.5)) * 14.0
			var proj := TowerLook.projectile(look)
			if proj != "":   # Fraktionsprojektil (Pfeil, Bolzen, Axt, Seelenfeuer) fliegt zum Ziel, Treffer beim Ankommen
				var flight := clampf(tip.distance_to(to) / 520.0 + 0.05, 0.08, 0.28)
				_effects.append({"type": "proj", "from": tip, "to": to, "age": 0.0, "ttl": flight, "tint": col, "tier": tier,
						"sprite": "fx/proj/" + proj, "hit": TowerLook.hit_kind(look), "hit_col": _hit_color(look), "on_screen": on_screen})
			else:
				_effects.append({"type": "bolt", "from": tip, "to": to, "age": 0.0, "ttl": ttl, "tint": col, "tier": tier})
				_effects.append({"type": "spark", "pos": to, "age": 0.0, "ttl": SPARK_TTL})
	runner.shots.clear()

## Faerbung der Treffer-Partikel je Stil (Funken getoent mit der Turmfarbe, die anderen tragen eigene Farben).
func _hit_color(look: Dictionary) -> Color:
	return TowerLook.tint(look).lerp(Color.WHITE, 0.5) if TowerLook.hit_kind(look) == "spark" else Color.WHITE

## Projektil ist angekommen: Funke + Fraktions-Partikel am Ziel.
func _projectile_hit(fx: Dictionary) -> void:
	_effects.append({"type": "spark", "pos": fx["to"], "age": 0.0, "ttl": SPARK_TTL})
	if fx["on_screen"] and not _reduce:
		_particles.burst(fx["hit"], fx["to"], fx["hit_col"])

## Treffer-Blitz (HP gesunken) aus dem Sim-Zustand; Tod/Ankunft/Ertrag kommen als Sim-Ereignisse (world.events).
func _watch_enemies(w: SimWorld, delta: float) -> void:
	if w.tick != _scan_tick:   # HP aendert sich nur beim Sim-Tick, nicht pro Render-Frame
		_scan_tick = w.tick
		for e in w.entities:
			if e is Enemy and e.alive:
				var en := e as Enemy
				var prev: int = _hp_seen.get(en.id, en.hp)
				if en.hp < prev:
					if not _reduce:   # kein Aufblitzen bei reduzierten Effekten (Photosensitivitaet)
						_flash[en.id] = 0.1
					Audio.play("hit", _ent_pos(en))
				_hp_seen[en.id] = en.hp
			elif e is Building and e.alive:
				_watch_building_change(e as Building)
		_bld_baseline = true
	for id in _flash.keys():
		_flash[id] -= delta
		if _flash[id] <= 0.0:
			_flash.erase(id)

func _consume_events(w: SimWorld, vis: Rect2) -> void:
	for ev in runner.events:
		var snd := SoundMap.for_event(ev)
		if snd != "" and ev.has("x"):
			Audio.play(snd, Vector2(fx_to_px(ev["x"]), fx_to_px(ev["y"])))
		match ev["type"]:
			"enemy_died":
				_hp_seen.erase(ev["id"])
				_flash.erase(ev["id"])
				var p := Vector2(fx_to_px(ev["x"]), fx_to_px(ev["y"]))
				if vis.has_point(p):
					_effects.append({"type": "spark", "pos": p, "age": 0.0, "ttl": SPARK_TTL})
					if not _reduce:
						_particles.burst("coin", p + Vector2(0, -8))
					_popup(p + Vector2(-6, -14), "+%d" % int(ev.get("gold", 0)), Color(1.0, 0.86, 0.3))
			"round_bonus":   # Rundenbonus: Gold-Popup am Ziel
				_popup(_cell_rect(w.map.goal).get_center() + Vector2(-10, -24), "+%d" % int(ev["gold"]), Color(1.0, 0.86, 0.3))
			"build_rejected":
				if ev["player"] == runner.local_player:
					flash_cell(ev["cell"])
			"tower_upgraded":
				var up := _cell_rect(ev["cell"]).get_center()
				if ev["player"] == runner.local_player:
					Audio.play("upgrade")
				if vis.has_point(up):
					if not _reduce:
						_particles.burst("coin", up + Vector2(0, -8))
					_popup(up + Vector2(-8, -14), tr("Stufe %d") % int(w.shop_defs[ev["item"]]["tier"]), Color(0.6, 1.0, 0.7))
			"tower_sold":
				var cp := _cell_rect(ev["cell"]).get_center()
				if ev["player"] == runner.local_player:
					Audio.play("buy")
				if vis.has_point(cp):
					if not _reduce:
						_particles.burst("smoke", cp, Color(1, 1, 1, 0.7))
					_popup(cp + Vector2(-8, -14), "+%d" % int(ev.get("refund", 0)), Color(1.0, 0.86, 0.3))
			"enemy_reached_goal":
				_hp_seen.erase(ev["id"])
				_flash.erase(ev["id"])
				var cam := get_viewport().get_camera_2d()
				if cam != null and cam.has_method("add_shake"):
					cam.add_shake(0.35)
	runner.events.clear()

## Neues Gebäude aus dem Sim-Zustand erkennen -> Sound + Animation.
func _watch_building_change(b: Building) -> void:
	if not _bld_seen.has(b.id):
		_bld_seen[b.id] = 0
		if _bld_baseline:
			_built[b.id] = BUILD_TIME
			var p := _ent_pos(b)
			Audio.play("place", p)
			Audio.play("buy")
			if not _reduce:
				_particles.burst("smoke", p + Vector2(0, 8), Color(1, 1, 1, 0.7))

## Welle gestartet / Game Over.
func _watch_state(w: SimWorld) -> void:
	var wave := w.wave_number()
	if _wave_seen >= 0 and wave > _wave_seen:
		Audio.play("wave_start")
	_wave_seen = wave
	var lost := w.is_lost()
	if lost and not _lost_seen:
		Audio.play("game_over")
	_lost_seen = lost

## Schwebende Zahl (gedrosselt, nur bei lesbarem Zoom, abschaltbar).
func _popup(pos: Vector2, text: String, color: Color) -> void:
	if _reduce or _popup_n >= MAX_POPUPS:
		return
	var cam := get_viewport().get_camera_2d()
	if cam != null and cam.zoom.x < 0.5:
		return
	_popup_n += 1
	_effects.append({"type": "popup", "pos": pos, "text": text, "color": color, "age": 0.0, "ttl": POPUP_TTL})

func _watch_buildings(delta: float) -> void:
	for id in _built.keys():
		_built[id] -= delta
		if _built[id] <= 0.0:
			_built.erase(id)
	for id in _pop.keys():
		_pop[id] -= delta
		if _pop[id] <= 0.0:
			_pop.erase(id)
	for id in _recoil.keys():
		var tw: Tower = sim_world.get_entity(id) as Tower if sim_world != null else null
		var rate := 7.0 if tw == null else clampf(20.0 / float(maxi(tw.cooldown, 1)) * 0.9, 3.0, 20.0)   # schneller Schuss: kuerzerer Rueckstoss
		_recoil[id] = maxf(0.0, _recoil[id] - delta * rate)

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
	if runner == null or sim_world == null:
		return
	var w := sim_world
	var vis := _visible_rect()
	_glow_pos.resize(0)
	_glow_col.resize(0)
	_glow_scale.resize(0)
	_draw_grid_hint(vis)
	_draw_areas(w)
	_draw_zones(w)
	_draw_path(w)
	_draw_markers(w)
	_draw_base(w)
	_ov_air.resize(0)
	_ov_star.resize(0)
	_bar_c.resize(0)
	_bar_w.resize(0)
	_bar_r.resize(0)
	_bar_h.resize(0)
	_bar_col.resize(0)
	_vis_ents.clear()
	_vis_pos.resize(0)
	_vis_keys.resize(0)
	for e in w.entities:
		if not e.alive:
			continue
		if e is Building or (e is Enemy and not (e as Enemy).flying):
			var p := _ent_pos(e)
			if vis.has_point(p):
				# Sortierschluessel: y (1/8 px) in den oberen Bits, Slot unten -> native Sortierung ohne Lambda
				_vis_keys.append((int(p.y * 8.0) << 20) | _vis_ents.size())
				_vis_ents.append(e)
				_vis_pos.append(p)
	_vis_keys.sort()
	for k in _vis_keys:
		var slot: int = k & 0xFFFFF
		var ent = _vis_ents[slot]
		if ent is Building:
			_draw_building(ent, _vis_pos[slot], ent.id == selected_id)
		else:
			_draw_enemy(ent, _vis_pos[slot])
	for e in w.enemies:   # Flieger ueber allem anderen (ueber Tuermen, Felsen, Maze)
		if e.alive and e.flying:
			var fp := _ent_pos(e)
			if vis.has_point(fp):
				_draw_flyer(e, fp)
	_flush_overlays()
	_draw_projectiles()
	_draw_popups()
	_draw_flashes()
	_draw_ghost(w)

## Fliegende Fraktionsprojektile (normale Blendung): Pfeil/Bolzen gerade, Axt dreht sich, Stein im Bogen, Seelenfeuer mit Schweif.
func _draw_projectiles() -> void:
	for fx in _effects:
		if fx["type"] != "proj":
			continue
		var k: float = clampf(float(fx["age"]) / float(fx["ttl"]), 0.0, 1.0)
		var a: Vector2 = fx["from"]
		var b: Vector2 = fx["to"]
		var pos := a.lerp(b, k)
		var ang := (b - a).angle()
		var name: String = fx["sprite"]
		if name.ends_with("/stone"):
			var lift := sin(k * PI) * a.distance_to(b) * 0.18
			pos.y -= lift
			ang = 0.0
		elif name.ends_with("/axe"):
			ang = float(fx["age"]) * 26.0
		var sc := 1.0 + 0.12 * float(int(fx["tier"]) - 1)
		_spr(name, pos, Vector2(sc, sc), Color.WHITE, ang)

func _draw_popups() -> void:
	if _popup_n <= 0:
		return
	var font := ThemeDB.fallback_font
	for fx in _effects:
		if fx["type"] != "popup":
			continue
		var k: float = float(fx["age"]) / float(fx["ttl"])
		var pos: Vector2 = fx["pos"] + Vector2(0, -20.0 * k)
		var col: Color = fx["color"]
		col.a = 1.0 - k * k
		draw_string_outline(font, pos, fx["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, Color(0.1, 0.08, 0.13, col.a))
		draw_string(font, pos, fx["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)

func _draw_grid_hint(vis: Rect2) -> void:
	if ghost_item == "":
		return
	var cam := get_viewport().get_camera_2d()
	if cam == null or cam.zoom.x < 0.6:
		return
	var m := sim_world.map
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
	var c := _cell_rect(w.map.goal).get_center()
	var shake := Vector2(sin(_t * 70.0) * 2.0, 0.0) * (_base_hit / 0.35)
	var tint := Color(1, 1, 1).lerp(Color(1.0, 0.45, 0.45), clampf(_base_hit / 0.35, 0.0, 1.0))
	var k := 0.8
	var center := c + Vector2(0, -4) + shake
	_spr("base/castle", center, Vector2(k, k), tint)
	var apex := center + Vector2(0, -36 * k) + Vector2(5, 0)
	_spr(_N_FLAG[int(_t * 6.0) % 4], apex + Vector2(5, 1), Vector2(0.9, 0.9))
	var hp_ratio := clampf(float(w.lives) / float(w.rules["lives"]), 0.0, 1.0)
	_draw_bar(c + Vector2(0, -46), 40.0, hp_ratio, Color(0.36, 0.82, 0.42) if hp_ratio > 0.35 else Color(0.9, 0.3, 0.3))
	var hs := Art.region("icon/heart")
	draw_texture_rect_region(Art.atlas(), Rect2(c + Vector2(-28, -53), hs.size * 0.6), hs)

func _draw_bar(center: Vector2, width: float, ratio: float, col: Color, h := 5.0) -> void:
	var r := Rect2(center - Vector2(width * 0.5, h * 0.5), Vector2(width, h))
	draw_rect(r.grow(1.0), Color(0.11, 0.09, 0.13, 0.85))
	draw_rect(Rect2(r.position, Vector2(r.size.x * ratio, r.size.y)), col)
	draw_rect(Rect2(r.position, Vector2(r.size.x * ratio, r.size.y * 0.4)), Color(1, 1, 1, 0.25))

func _queue_bar(center: Vector2, width: float, ratio: float, col: Color, h: float) -> void:
	_bar_c.append(center)
	_bar_w.append(width)
	_bar_r.append(ratio)
	_bar_h.append(h)
	_bar_col.append(col)

## Zweiter Durchgang: Luft-Symbole, Sterne (je eine Textur => ein Batch), danach alle Lebensleisten (untexturierte Rechtecke => ein Batch).
func _flush_overlays() -> void:
	if not _ov_air.is_empty():
		var tex := AirIcon.texture()
		for c in _ov_air:
			draw_texture_rect(tex, Rect2(c - Vector2(5.2, 5.2), Vector2(10.4, 10.4)), false)
	if not _ov_star.is_empty():
		var st := StarIcon.texture()
		var h := StarIcon.SIZE * 0.5
		for c in _ov_star:
			draw_texture_rect(st, Rect2(c - Vector2(h, h), Vector2(StarIcon.SIZE, StarIcon.SIZE)), false)
	for i in _bar_c.size():
		var r := Rect2(_bar_c[i] - Vector2(_bar_w[i] * 0.5, _bar_h[i] * 0.5), Vector2(_bar_w[i], _bar_h[i]))
		draw_rect(r.grow(1.0), Color(0.11, 0.09, 0.13, 0.85))
	for i in _bar_c.size():
		var r := Rect2(_bar_c[i] - Vector2(_bar_w[i] * 0.5, _bar_h[i] * 0.5), Vector2(_bar_w[i], _bar_h[i]))
		draw_rect(Rect2(r.position, Vector2(r.size.x * _bar_r[i], r.size.y)), _bar_col[i])
	for i in _bar_c.size():
		var r := Rect2(_bar_c[i] - Vector2(_bar_w[i] * 0.5, _bar_h[i] * 0.5), Vector2(_bar_w[i], _bar_h[i]))
		draw_rect(Rect2(r.position, Vector2(r.size.x * _bar_r[i], r.size.y * 0.4)), Color(1, 1, 1, 0.25))

func _draw_enemy(e: Enemy, p: Vector2) -> void:
	var look: Array = ENEMY_LOOK.get(e.type_id, ENEMY_LOOK["normal"])
	var sc: float = look[1]
	var tint: Color = look[0]
	var frame := int(_t * 9.0 + e.id) % 4
	var hopping := absf(sin(_t * 9.0 * PI * 0.25 * 2.0 + e.id))
	var flipped := false
	flipped = e.nxt.x < e.cur.x
	var variant := e.type_index % 3
	_spr("fx/shadow", p + Vector2(0, 7 * sc), Vector2(0.55 * sc, 0.55 * sc))
	var name: String = _N_FLASH[frame] if _flash.has(e.id) else _N_ENEMY[variant][frame]
	var body := p + Vector2(0, -3 * sc - hopping * 0.8)
	_spr(name, body, Vector2((-1.0 if flipped else 1.0) * sc, sc), Color.WHITE if _flash.has(e.id) else tint)
	if e.hp < e.max_hp:
		_queue_bar(p + Vector2(0, -17 * sc), 18.0 * maxf(sc, 0.9), clampf(float(e.hp) / float(maxi(e.max_hp, 1)), 0.0, 1.0),
			Color(0.45, 0.9, 0.45), 3.0)

## Flieger: Schatten am Boden, Koerper erhoeht mit Fluegelschlag; Tint hellblau, kleine Lebensleiste ueber dem Koerper.
func _draw_flyer(e: Enemy, p: Vector2) -> void:
	var lift := 22.0 + 2.0 * sin(_t * 6.0 + e.id)
	var flap := 0.55 + 0.45 * absf(sin(_t * 14.0 + e.id))
	_spr("fx/shadow", p + Vector2(0, 8), Vector2(0.5, 0.5))
	var body := p + Vector2(0, -lift)
	var wing := Color(0.75, 0.9, 1.0, 0.85)
	draw_colored_polygon(PackedVector2Array([body, body + Vector2(-16, -9 * flap), body + Vector2(-9, 3)]), wing)
	draw_colored_polygon(PackedVector2Array([body, body + Vector2(16, -9 * flap), body + Vector2(9, 3)]), wing)
	var name: String = _N_FLASH[0] if _flash.has(e.id) else _N_ENEMY[e.type_index % 3][int(_t * 9.0 + e.id) % 4]
	_spr(name, body + Vector2(0, -1), Vector2(0.8, 0.8), Color.WHITE if _flash.has(e.id) else Color(0.6, 0.9, 1.3))
	if e.hp < e.max_hp:
		_queue_bar(body + Vector2(0, -16), 18.0, clampf(float(e.hp) / float(maxi(e.max_hp, 1)), 0.0, 1.0), Color(0.45, 0.9, 0.45), 3.0)

func _add_glow(pos: Vector2, color: Color, sc: float) -> void:
	_glow_pos.append(pos)
	_glow_col.append(color)
	_glow_scale.append(sc)

## Sprite-Name (def_id, tier); unbekannte def_ids (neue Shop-Eintraege) werden einmalig nachgetragen.
static func _building_name(def_id: String, tier: int) -> String:
	if not _N_BUILDING.has(def_id):
		var a := PackedStringArray()
		for t in 6:
			a.append("building/%s/%d" % [def_id, t])
		_N_BUILDING[def_id] = a
	return _N_BUILDING[def_id][tier]

## Deferred Overlays (zweiter Durchgang nach allen Sprites): haelt das Batching der Atlas-Sprites zusammen (Draw-Calls, docs/PERF.md).
var _ov_air := PackedVector2Array()     ## Luft-Symbol-Mittelpunkte
var _ov_star := PackedVector2Array()    ## Stufenstern-Mittelpunkte
var _bar_c := PackedVector2Array()
var _bar_w := PackedFloat32Array()
var _bar_r := PackedFloat32Array()
var _bar_h := PackedFloat32Array()
var _bar_col := PackedColorArray()

static var _N_HEAD := {}   ## "<kopf>/<stufe>" -> Regionsname

static func _head_name(head: String, tier: int) -> String:
	var key := "%s/%d" % [head, tier]
	if not _N_HEAD.has(key):
		_N_HEAD[key] = "head/" + key
	return _N_HEAD[key]

func _draw_building(b: Building, p: Vector2, selected: bool) -> void:
	var tier := Art.tier(0)
	var pop: float = _pop.get(b.id, 0.0) / 0.3
	var sx := 1.0 + 0.06 * pop
	var sy := 1.0 - 0.06 * pop + 0.012 * sin(_t * 2.0 + b.id)
	var bt: float = _built.get(b.id, 0.0) / BUILD_TIME   # 1 -> 0 waehrend der Bau-Animation
	var prog := 1.0 - bt
	var back := 1.0 + 2.70158 * pow(prog - 1.0, 3.0) + 1.70158 * pow(prog - 1.0, 2.0)   # ease-out-back
	_spr("fx/shadow", p + Vector2(0, 12), Vector2(1.2, 1.1) * clampf(prog * 1.5, 0.0, 1.0))
	if bt > 0.0:
		sx *= 0.8 + 0.2 * back
		sy *= 0.8 + 0.2 * back
		p += Vector2(0, -14.0 * bt * bt)
	var sprite_center := p + Vector2(0, -8 + 8 * (1.0 - sy))
	var tw := b as Tower
	if tw != null and tw.mode == "stone":
		_draw_stone(p, sx, sy)
	else:
		tier = TowerLook.tier_index(tw.tier if tw != null else 1)   # Stufe bestimmt die Sprite-Variante
		var look: Dictionary = sim_world.shop_defs.get(b.def_id, {})
		var tint := TowerLook.tier_tint(look, tw.tier if tw != null else 1)   # hoehere Stufen leuchten staerker
		var ts := TowerLook.tier_scale(tw.tier if tw != null else 1)           # ... und sind groesser
		sx *= ts
		sy *= ts
		sprite_center += Vector2(0, -(ts - 1.0) * 14.0)
		var accent := TowerLook.tint(look)   # Effektfarbe (Glut, Treffer); Sprites mit eigener Farbwelt werden nicht getoent
		if tw != null and tw.tier >= 2:
			_add_glow(p + Vector2(0, -4), Color(accent.r, accent.g, accent.b, 0.07 * float(mini(tw.tier, 5))), 0.8 + 0.25 * float(mini(tw.tier, 5)))
		if tw != null and TowerLook.is_master(tw.tier):   # Meisterstufe: pulsierende Aura in der Fraktionsfarbe
			var mc := TowerLook.master_color(look)
			var pulse_m := 0.5 + 0.5 * sin(_t * 2.2 + b.id)
			_add_glow(p + Vector2(0, -6), Color(mc.r, mc.g, mc.b, 0.16 + 0.12 * pulse_m), 2.0 + 0.3 * float(tw.tier - 5))
		_spr(_building_name(TowerLook.sprite_base(look), tier), sprite_center, Vector2(sx, sy), tint)
		var head := TowerLook.head_sprite(look)
		if tw != null and head != "":
			var rc: float = _recoil.get(b.id, 0.0)
			var hname := _head_name(head, tier)
			var dy := TowerLook.head_dy(look)
			if TowerLook.head_mode(look) == "aim":
				var ang: float = _aim.get(b.id, -PI * 0.5)
				var hp := p + Vector2(0, dy) - Vector2.from_angle(ang) * (2.5 * rc)
				_spr(hname, hp, Vector2.ONE, tint, ang)
			else:
				var bob := sin(_t * 2.5 + b.id) * 1.2
				var s := 1.0 + 0.22 * rc
				var hp := p + Vector2(0, dy + bob)
				_spr(hname, hp, Vector2(s, s), tint)
				_add_glow(hp, Color(accent.r * 0.9, accent.g * 0.8, accent.b * 0.6, 0.35 + 0.3 * rc), 0.9 + 0.5 * rc)
	if tw != null and tw.mode != "stone" and tw.targets == "both":   # kleines Luft-Symbol oben rechts: dieser Turm greift Flieger an
		_ov_air.append(p + Vector2(TILE * 0.5 - 5.0, -TILE * 0.5 + 5.0))
	if tw != null and tw.mode != "stone" and TowerLook.is_master(tw.tier):   # Meisterstufe: Edelsteine (1-3) in Fraktionsfarbe statt Sterne
		var mc2 := TowerLook.master_color(sim_world.shop_defs.get(b.def_id, {}))
		var gems := tw.tier - 5
		for si in gems:
			_draw_gem(p + Vector2((float(si) - float(gems - 1) * 0.5) * 11.0, 14.0), 5.0, mc2)
	elif tw != null and tw.mode != "stone" and tw.tier >= 2:   # Stufenpunkte: Sterne unter dem Turm
		for si in tw.tier - 1:
			_ov_star.append(p + Vector2((float(si) - float(tw.tier - 2) * 0.5) * 9.0, 13.0))
	if selected:
		var pulse := 0.5 + 0.5 * sin(_t * 4.0)
		draw_rect(Rect2(p - Vector2(TILE, TILE) * 0.5, Vector2(TILE, TILE)).grow(2), Color(1, 1, 1, 0.55 + 0.35 * pulse), false, 2.0)
		if b is Tower:
			var r := fx_to_px((b as Tower).range_fx)
			draw_circle(p, r, Color(1, 1, 1, 0.06))
			draw_arc(p, r, 0.0, TAU, 72, Color(1, 1, 1, 0.5), 2.0, true)

## Kleiner Stern (Stufenanzeige), dunkler Rand fuer Lesbarkeit.
func _draw_star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + TAU * float(i) / 10.0
		var rr := r if i % 2 == 0 else r * 0.45
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.2, 0.12, 0.05, 0.9), 1.0, true)

## Edelstein (Meisterstufe): Raute in Fraktionsfarbe mit goldenem Rand.
func _draw_gem(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.8, 0), c + Vector2(0, r), c + Vector2(-r * 0.8, 0)])
	draw_colored_polygon(pts, col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color(1.0, 0.86, 0.3), 1.4, true)
	draw_circle(c + Vector2(-r * 0.25, -r * 0.3), r * 0.22, Color(1, 1, 1, 0.9))

## Stein: grauer Brocken (reiner Wegblocker).
func _draw_stone(p: Vector2, sx: float, sy: float) -> void:
	var c := p + Vector2(0, 2)
	var pts := TowerLook.stone_polygon(c, TILE * 0.46 * sx)
	var sh := PackedVector2Array()
	for q in pts:
		sh.append(q + Vector2(1.5, 3.0))
	draw_colored_polygon(sh, Color(0, 0, 0, 0.3))
	draw_colored_polygon(pts, TowerLook.STONE_COLOR * Color(1, 1, 1, 1))
	var hl := TowerLook.stone_polygon(c + Vector2(-2, -3), TILE * 0.3 * sy)
	draw_colored_polygon(hl, Color(0.72, 0.73, 0.78))
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.25, 0.26, 0.3), 1.5, true)

## Vorschau neu berechnen, wenn sich Kachel/Auswahl/Hindernisse/Gold ändern (und alle 0,5 s wegen Gegnern).
func _update_preview(w: SimWorld) -> void:
	if ghost_item == "" or not w.shop_defs.has(ghost_item) or not w.map.in_bounds(hover_cell):
		preview = null
		_prev_key = []
		return
	var key := [hover_cell, ghost_item, w.map.fields_version, w.gold_of(runner.local_player), w.tick / 10]
	if key != _prev_key:
		_prev_key = key
		preview = BuildPreview.evaluate(w, runner.local_player, ghost_item, hover_cell)

## Maßstab für Beschriftungen/Linien, damit sie auch bei kleinem Zoom lesbar bleiben.
func _ui_scale() -> float:
	var cam := get_viewport().get_camera_2d()
	return clampf(1.0 / cam.zoom.x, 1.0, 2.6) if cam != null else 1.0

func _text_at(pos: Vector2, text: String, color: Color, base_size := 16) -> void:
	var font := ThemeDB.fallback_font
	var size := int(base_size * _ui_scale())
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := pos - Vector2(w * 0.5, 0.0)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0.08, 0.06, 0.1, 0.9))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

const AREA_COLORS := [Color(0.35, 0.65, 1.0), Color(1.0, 0.6, 0.25), Color(0.45, 0.9, 0.45), Color(0.9, 0.45, 0.9),
	Color(1.0, 0.9, 0.35), Color(0.4, 0.9, 0.9), Color(1.0, 0.45, 0.45), Color(0.7, 0.7, 0.75)]
var _area_key := ""
var _area_rects: Dictionary = {}   ## Spieler -> Rect2 (Kachelraster, Bauzonen sind Rechtecke)

## Koop-Bauzonen: je Spieler ein farbig getoentes Rechteck, der eigene Bereich staerker und beschriftet.
func _draw_areas(w: SimWorld) -> void:
	var m := w.map
	if not m.areas_active:
		return
	var key := "%s|%d|%d" % [str(w.roster), m.width, m.height]
	if key != _area_key:
		_area_key = key
		_area_rects.clear()
		for y in m.height:
			for x in m.width:
				var o := m.area_owner(Vector2i(x, y))
				if o < 0:
					continue
				var r := Rect2(Vector2(x, y), Vector2.ONE)
				_area_rects[o] = r if not _area_rects.has(o) else (_area_rects[o] as Rect2).merge(r)
	for o in _area_rects:
		var col: Color = AREA_COLORS[o % AREA_COLORS.size()]
		var tr_rect: Rect2 = _area_rects[o]
		var px := Rect2(tr_rect.position * TILE, tr_rect.size * TILE)
		var mine: bool = o == runner.local_player
		draw_rect(px, Color(col.r, col.g, col.b, 0.2 if mine else 0.09))
		draw_rect(px.grow(-1.0), Color(col.r, col.g, col.b, 0.9 if mine else 0.45), false, (3.0 if mine else 1.5) * _ui_scale())
		if mine:
			_text_at(px.position + Vector2(px.size.x * 0.5, 14.0 * _ui_scale()), tr("Dein Bereich"), Color(col.r, col.g, col.b), 14)

func _zone_rect(c: Vector2i, r: int) -> Rect2:
	return Rect2(Vector2(c - Vector2i(r, r)) * TILE, Vector2.ONE * float(2 * r + 1) * TILE)

## Sperrzonen um Spawn, Checkpoints und Ziel: dezenter Rahmen, beim Bauen rot getönt.
func _draw_zones(w: SimWorld) -> void:
	var m := w.map
	var centers: Array[Vector2i] = [m.spawn]
	centers.append_array(m.targets())
	var tint := Color(1.0, 0.25, 0.25, 0.16 if ghost_item != "" else 0.0)
	for c in centers:
		var r := _zone_rect(c, m.zone_radius).intersection(map_rect())
		if tint.a > 0.0:
			draw_rect(r, tint)
		draw_rect(r, Color(1, 1, 1, 0.3), false, 2.0 * _ui_scale())

func _path_points(cells: Array[Vector2i]) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for c in cells:
		pts.append(_cell_rect(c).get_center())
	return pts

func _draw_polyline_path(pts: PackedVector2Array, col: Color, width: float) -> void:
	if pts.size() < 2:
		return
	draw_polyline(pts, col, width, true)
	var step := 6   # Richtungspfeile
	for i in range(3, pts.size() - 1, step):
		var d := (pts[i + 1] - pts[i]).normalized()
		var n := d.orthogonal()
		var k := width * 1.6
		draw_colored_polygon(PackedVector2Array([pts[i] + d * k, pts[i] - d * k * 0.6 + n * k * 0.8, pts[i] - d * k * 0.6 - n * k * 0.8]), col)

## Kürzester Weg (Gold); mit gültigem Geisterbild stattdessen der Weg NACH dem Bau (Türkis).
func _draw_path(w: SimWorld) -> void:
	if not show_path:
		return
	var width := 3.0 * _ui_scale()
	if preview != null and preview.ok and preview.path.size() >= 2:
		_draw_polyline_path(_path_points(preview.path), Color(0.35, 1.0, 0.85, 0.85), width)
		return
	if _path_ver != w.map.fields_version:
		_path_ver = w.map.fields_version
		_path_px = _path_points(w.map.path_cells())
	_draw_polyline_path(_path_px, Color(1.0, 0.82, 0.25, 0.75), width)

## Spawn (grün), nummerierte Checkpoints (Reihenfolge Pflicht), Ziel-Beschriftung.
func _draw_markers(w: SimWorld) -> void:
	var m := w.map
	var k := _ui_scale()
	var sc := _cell_rect(m.spawn).get_center()
	draw_circle(sc, 13.0 * k, Color(0.25, 0.85, 0.4, 0.9))
	draw_arc(sc, 13.0 * k, 0.0, TAU, 32, Color(1, 1, 1, 0.9), 2.0 * k, true)
	_text_at(sc + Vector2(0, 5.5 * k), "S", Color(0.05, 0.2, 0.08), 18)
	_text_at(sc + Vector2(0, -20.0 * k), tr("Start"), Color(0.7, 1.0, 0.75), 14)
	for i in m.checkpoints.size():
		var c := _cell_rect(m.checkpoints[i]).get_center()
		draw_circle(c, 13.0 * k, Color(1.0, 0.8, 0.2, 0.95))
		draw_arc(c, 13.0 * k, 0.0, TAU, 32, Color(1, 1, 1, 0.9), 2.0 * k, true)
		_text_at(c + Vector2(0, 6.5 * k), str(i + 1), Color(0.25, 0.15, 0.02), 20)
		_text_at(c + Vector2(0, -20.0 * k), tr("Checkpoint"), Color(1.0, 0.9, 0.5), 14)
	_text_at(_cell_rect(m.goal).get_center() + Vector2(0, 30.0 * k), tr("Ziel"), Color(1.0, 0.8, 0.8), 14)

func _draw_flashes() -> void:
	for fx in _effects:
		if fx["type"] == "cellflash":
			var a: float = 1.0 - float(fx["age"]) / float(fx["ttl"])
			var r := Rect2(fx["pos"] - Vector2(TILE, TILE) * 0.5, Vector2(TILE, TILE))
			draw_rect(r, Color(1.0, 0.2, 0.2, 0.5 * a))
			draw_rect(r, Color(1.0, 0.4, 0.4, a), false, 3.0)

func _draw_ghost(w: SimWorld) -> void:
	if preview == null or ghost_item == "" or not w.shop_defs.has(ghost_item) or not w.map.in_bounds(hover_cell):
		return
	var def: Dictionary = w.shop_defs[ghost_item]
	var ok := preview.ok
	var r := _cell_rect(hover_cell)
	var col := Color(0.35, 1.0, 0.45) if ok else Color(1.0, 0.3, 0.3)
	draw_rect(r, Color(col.r, col.g, col.b, 0.32))
	draw_rect(r, Color(col.r, col.g, col.b, 0.9), false, 2.0)
	var c := r.get_center()
	var gtype: String = def.get("type", ghost_item)
	var gcol := TowerLook.body_mod(def) * (Color(1, 1, 1, 0.7) if ok else Color(1, 0.6, 0.6, 0.7))
	if gtype == "stone":
		draw_colored_polygon(TowerLook.stone_polygon(c + Vector2(0, 2), TILE * 0.46), Color(0.55, 0.56, 0.6, 0.75 if ok else 0.5))
	else:
		_spr("building/%s/%d" % [TowerLook.sprite_base(def), TowerLook.tier_index(int(def.get("tier", 1)))], c + Vector2(0, -8), Vector2.ONE, gcol)
	if def["kind"] == "tower" and int(def["range"]) > 0:
		draw_circle(c, fx_to_px(def["range"]), Color(1, 1, 1, 0.06))
		draw_arc(c, fx_to_px(def["range"]), 0.0, TAU, 72, Color(1, 1, 1, 0.65), 2.0, true)
	_text_at(c + Vector2(0, -26.0 * _ui_scale()), preview.summary(), Color(0.7, 1.0, 0.8) if ok else Color(1.0, 0.55, 0.5), 14)

## Additive Ebene: Blitze, Glühen, Explosionskern.
func _draw_fx() -> void:
	if runner == null or sim_world == null:
		return
	var atlas := Art.atlas()
	var glow := Art.region("fx/glow")
	for gi in _glow_pos.size():
		var gs: float = _glow_scale[gi] * 1.1
		_fx.draw_texture_rect_region(atlas, Rect2(_glow_pos[gi] - glow.size * 0.5 * gs, glow.size * gs), glow, _glow_col[gi])
	for e in _effects:
		var a: float = 1.0 - float(e["age"]) / float(e["ttl"])
		match e["type"]:
			"bolt":
				var bt: int = e.get("tier", 1)
				var bc: Color = e.get("tint", Color(0.6, 0.8, 1.0))   # Farbe des Turms; hoehere Stufe: breiter, mit zweitem Strahl
				var wide := 7.0 + 3.0 * float(bt - 1)
				_fx.draw_line(e["from"], e["to"], Color(bc.r, bc.g, bc.b, 0.45 * a), wide, true)
				_fx.draw_line(e["from"], e["to"], Color(0.95, 0.98, 1.0, a), 2.2 + 0.8 * float(bt - 1), true)
				if bt >= 2:
					var off: Vector2 = (e["to"] - e["from"]).orthogonal().normalized() * 3.0
					_fx.draw_line(e["from"] + off, e["to"] + off, Color(bc.r, bc.g, bc.b, 0.6 * a), 1.4, true)
					if bt >= 3:
						_fx.draw_line(e["from"] - off, e["to"] - off, Color(bc.r, bc.g, bc.b, 0.6 * a), 1.4, true)
				_fx.draw_texture_rect_region(atlas, Rect2(e["from"] - glow.size * 0.3, glow.size * 0.6), glow, Color(bc.r, bc.g, bc.b, a))
			"proj":   # leuchtender Schweif hinter dem Projektil
				var pk: float = clampf(float(e["age"]) / float(e["ttl"]), 0.0, 1.0)
				var pc: Color = e.get("tint", Color.WHITE)
				var pa: Vector2 = e["from"]
				var pb: Vector2 = e["to"]
				_fx.draw_line(pa.lerp(pb, maxf(0.0, pk - 0.35)), pa.lerp(pb, pk), Color(pc.r, pc.g, pc.b, 0.5), 2.0 + float(int(e["tier"]) - 1), true)
			"spark":
				var f := mini(3, int(float(e["age"]) / float(e["ttl"]) * 4.0))
				var r := Art.region("fx/spark/%d" % f)
				_fx.draw_texture_rect_region(atlas, Rect2(e["pos"] - r.size * 0.5, r.size), r, Color(1, 1, 1, 1.0))
			"explosion":
				var f := mini(5, int(float(e["age"]) / float(e["ttl"]) * 6.0))
				var r := Art.region("fx/explosion/%d" % f)
				var s: float = maxf(0.6, float(e["radius"]) / 30.0)
				var ec: Color = e.get("tint", Color.WHITE)
				_fx.draw_texture_rect_region(atlas, Rect2(e["pos"] - r.size * 0.5 * s, r.size * s), r, Color(ec.r, ec.g, ec.b, 0.9))
