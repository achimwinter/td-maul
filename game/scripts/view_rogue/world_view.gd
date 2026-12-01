class_name RogueWorldView
extends Node2D
## Zeichnet die Sim (nur lesend). Fixed-Point -> Pixel passiert ausschließlich hier (ADR-0005).
## Boden: RogueTerrainView (TileMapLayer). Gebäude/Gegner: Sprites aus dem Atlas (docs/ART.md), nach y sortiert.
## Effekte: additive FX-Ebene, CPUParticles2D (ParticleFx), Vignette + Tageszeit (Shader).

const TILE := 32.0
const BOLT_TTL := 0.12
const EXPLOSION_TTL := 0.36
const SPARK_TTL := 0.22

var runner: LevelRunner
var sim_world: RogueSimWorld:   ## die Rogue-Welt des Runners (der Runner selbst kennt nur SimBase)
	get: return runner.sim as RogueSimWorld
var hover_cell := Vector2i(-1, -1)
var ghost_item := ""            ## Shop-Gegenstand, der gerade platziert wird
var selected_id := 0            ## ausgewähltes Gebäude

var _terrain: RogueTerrainView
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
var _level_seen := -1
var _choices_seen := 0
var _lost_seen := false
const BUILD_TIME := 0.35
const POPUP_TTL := 0.9
const MAX_POPUPS := 14
var _scale_cache := {}          ## max_hp -> Groessenfaktor
var _glow_pos := PackedVector2Array()    ## pro Frame (parallele Arrays statt Dictionaries)
var _glow_col := PackedColorArray()
var _glow_scale := PackedFloat32Array()
var _t := 0.0
var _hp_seen := {}              ## Gegner-id -> letzte HP (Treffer-Erkennung)
var _flash := {}                ## Gegner-id -> Restzeit Treffer-Blitz
var _pop := {}                  ## Gebäude-id -> Restzeit "Ertrag"-Hüpfer
var _aim := {}                  ## Turm-id -> Blickwinkel
var _recoil := {}               ## Turm-id -> Rückstoß 0..1
var _base_hp_last := -1
var _base_hit := 0.0

## Vorberechnete Sprite-Namen (kein String-Format pro Objekt und Frame).
static var _N_BUILDING := {}    ## def_id -> PackedStringArray[tier]
static var _N_ENEMY: Array = []   ## [variante][frame]
static var _N_FLASH: PackedStringArray
static var _N_FLAG: PackedStringArray
static var _N_HEAD_SINGLE: PackedStringArray
static var _N_HEAD_AREA: PackedStringArray

static func _init_names() -> void:
	if not _N_ENEMY.is_empty():
		return
	for id in ["single", "area", "gold_gen", "exp_gen"]:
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
	_terrain = RogueTerrainView.new()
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
	if sim_world != null:
		_on_world_created()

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
	_scale_cache.clear()
	_scan_tick = -1
	_bld_seen.clear()
	_bld_baseline = false
	_built.clear()
	_popup_n = 0
	_wave_seen = -1
	_level_seen = -1
	_choices_seen = 0
	_lost_seen = false
	_particles.clear_all()
	_flash.clear()
	_pop.clear()
	_aim.clear()
	_recoil.clear()
	_base_hp_last = -1
	_terrain.build(sim_world.map)

func _ent_pos(e) -> Vector2:
	return Vector2(fx_to_px(e.x), fx_to_px(e.y))

# --- Update ------------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	if runner == null or sim_world == null:
		return
	var w := sim_world
	var vis := _visible_rect()
	_consume_shots(w, vis)
	_consume_events(w, vis)
	_watch_enemies(w, delta)
	_watch_buildings(delta)
	_watch_state(w)
	if _base_hp_last >= 0 and w.base_hp < _base_hp_last:
		_base_hit = 0.35
	_base_hp_last = w.base_hp
	_base_hit = maxf(0.0, _base_hit - delta)
	var i := _effects.size() - 1
	while i >= 0:
		var fx: Dictionary = _effects[i]
		fx["age"] += delta
		if fx["age"] >= fx["ttl"]:
			if fx["type"] == "popup":
				_popup_n -= 1
			_effects.remove_at(i)
		i -= 1
	var period := 4800.0   # Ticks pro Tag/Nacht-Zyklus (4 min)
	var v := 0.5 - 0.5 * cos(float(w.tick) * TAU / period)
	(_vignette.material as ShaderMaterial).set_shader_parameter("night", smoothstep(0.5, 1.0, v) * 0.75)
	queue_redraw()
	_fx.queue_redraw()

func _consume_shots(w: RogueSimWorld, vis: Rect2) -> void:
	for id in runner.shots:
		var tw := w.get_entity(id) as RogueTower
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
		if tw.mode == "area":
			var r := fx_to_px(tw.radius_fx)
			_effects.append({"type": "explosion", "pos": to, "radius": r, "age": 0.0, "ttl": EXPLOSION_TTL})
			if on_screen and not _reduce:
				_particles.burst("spark", to)
				_particles.burst("smoke", to, Color(1, 1, 1, 0.8))
		else:
			var tip := from + Vector2(0, -17) + Vector2.from_angle(_aim.get(id, -PI * 0.5)) * 14.0
			_effects.append({"type": "bolt", "from": tip, "to": to, "age": 0.0, "ttl": BOLT_TTL})
			_effects.append({"type": "spark", "pos": to, "age": 0.0, "ttl": SPARK_TTL})
	runner.shots.clear()

## Treffer-Blitz (HP gesunken) aus dem Sim-Zustand; Tod/Ankunft/Ertrag kommen als Sim-Ereignisse (world.events).
func _watch_enemies(w: RogueSimWorld, delta: float) -> void:
	if w.tick != _scan_tick:   # HP aendert sich nur beim Sim-Tick, nicht pro Render-Frame
		_scan_tick = w.tick
		for e in w.entities:
			if e is RogueEnemy and e.alive:
				var en := e as RogueEnemy
				var prev: int = _hp_seen.get(en.id, en.hp)
				if en.hp < prev:
					if not _reduce:   # kein Aufblitzen bei reduzierten Effekten (Photosensitivitaet)
						_flash[en.id] = 0.1
					Audio.play("hit", _ent_pos(en))
				_hp_seen[en.id] = en.hp
			elif e is RogueBuilding and e.alive:
				_watch_building_change(e as RogueBuilding)
		_bld_baseline = true
	for id in _flash.keys():
		_flash[id] -= delta
		if _flash[id] <= 0.0:
			_flash.erase(id)

func _consume_events(w: RogueSimWorld, vis: Rect2) -> void:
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
						_particles.burst("exp", p + Vector2(6, -10))
					var er: Dictionary = w.rules["enemy"]
					_popup(p + Vector2(-6, -14), "+%d" % int(er["gold"]), Color(1.0, 0.86, 0.3))
					_popup(p + Vector2(10, -24), "+%d" % int(er["exp"]), Color(0.78, 0.58, 1.0))
			"enemy_reached_base":
				_hp_seen.erase(ev["id"])
				_flash.erase(ev["id"])
				var cam := get_viewport().get_camera_2d()
				if cam != null and cam.has_method("add_shake"):
					cam.add_shake(0.35)
			"utility_produced":
				_pop[ev["id"]] = 0.3
				var u := w.get_entity(ev["id"]) as RogueBuilding
				if u != null:
					var p := _ent_pos(u)
					Audio.play(snd, p)
					if vis.has_point(p):
						if not _reduce:
							_particles.burst("coin" if ev["kind"] == "gold" else "exp", p + Vector2(0, -18))
						_popup(p + Vector2(0, -34), "+%d" % int(ev["amount"]),
							Color(1.0, 0.86, 0.3) if ev["kind"] == "gold" else Color(0.78, 0.58, 1.0))
	runner.events.clear()

## Kauf (neues Gebäude) und Upgrade (Stufe gestiegen) aus dem Sim-Zustand erkennen -> Sound + Animation.
func _watch_building_change(b: RogueBuilding) -> void:
	if not _bld_seen.has(b.id):
		_bld_seen[b.id] = b.level
		if _bld_baseline:
			_built[b.id] = BUILD_TIME
			var p := _ent_pos(b)
			Audio.play("place", p)
			Audio.play("buy")
			if not _reduce:
				_particles.burst("smoke", p + Vector2(0, 8), Color(1, 1, 1, 0.7))
	elif b.level > _bld_seen[b.id]:
		_bld_seen[b.id] = b.level
		_pop[b.id] = 0.3
		Audio.play("upgrade")

## Welle gestartet / Level-up / Level-up-Wahl getroffen / Game Over.
func _watch_state(w: RogueSimWorld) -> void:
	var wave := w.wave_number()
	if _wave_seen >= 0 and wave > _wave_seen:
		Audio.play("wave_start")
	_wave_seen = wave
	if _level_seen >= 0 and w.level > _level_seen:
		Audio.play("levelup")
		_level_up_effect(w)
	_level_seen = w.level
	var n := w.pending_choices.size()
	if n < _choices_seen:
		Audio.play("levelup_choice")
	_choices_seen = n
	var lost := w.is_lost()
	if lost and not _lost_seen:
		Audio.play("game_over")
	_lost_seen = lost

func _level_up_effect(w: RogueSimWorld) -> void:
	if _reduce:
		return
	var c := _cell_rect(w.map.base).get_center()
	_effects.append({"type": "levelup", "pos": c, "age": 0.0, "ttl": 1.1})
	for k in 3:
		_particles.burst("exp", c + Vector2.from_angle(k * TAU / 3.0) * 30.0)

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
		_recoil[id] = maxf(0.0, _recoil[id] - delta * 7.0)

## Größenfaktor nach HP relativ zur Start-HP der Welle (aus rules.json, nicht hartkodiert).
func _enemy_scale(max_hp: int) -> float:
	if _scale_cache.has(max_hp):
		return _scale_cache[max_hp]
	var hp0 := float(maxi(1, int(sim_world.rules["wave"]["hp0"])))
	var f := clampf(1.0 + 0.09 * log(maxf(float(max_hp) / hp0, 1.0)) / log(2.0), 1.0, 1.7)
	_scale_cache[max_hp] = f
	return f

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
	_draw_base(w)
	_vis_ents.clear()
	_vis_pos.resize(0)
	_vis_keys.resize(0)
	for e in w.entities:
		if not e.alive:
			continue
		if e is RogueBuilding or e is RogueEnemy:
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
		if ent is RogueBuilding:
			_draw_building(ent, _vis_pos[slot], ent.id == selected_id)
		else:
			_draw_enemy(ent, _vis_pos[slot])
	_draw_popups()
	_draw_ghost(w)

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

func _draw_base(w: RogueSimWorld) -> void:
	var c := _cell_rect(w.map.base).get_center()
	var shake := Vector2(sin(_t * 70.0) * 2.0, 0.0) * (_base_hit / 0.35)
	var tint := Color(1, 1, 1).lerp(Color(1.0, 0.45, 0.45), clampf(_base_hit / 0.35, 0.0, 1.0))
	var k := 0.8
	var center := c + Vector2(0, -4) + shake
	_spr("base/castle", center, Vector2(k, k), tint)
	var apex := center + Vector2(0, -36 * k) + Vector2(5, 0)
	_spr(_N_FLAG[int(_t * 6.0) % 4], apex + Vector2(5, 1), Vector2(0.9, 0.9))
	var hp_ratio := clampf(float(w.base_hp) / float(w.rules["base_hp"]), 0.0, 1.0)
	_draw_bar(c + Vector2(0, -46), 40.0, hp_ratio, Color(0.36, 0.82, 0.42) if hp_ratio > 0.35 else Color(0.9, 0.3, 0.3))
	var hs := Art.region("icon/heart")
	draw_texture_rect_region(Art.atlas(), Rect2(c + Vector2(-28, -53), hs.size * 0.6), hs)

func _draw_bar(center: Vector2, width: float, ratio: float, col: Color, h := 5.0) -> void:
	var r := Rect2(center - Vector2(width * 0.5, h * 0.5), Vector2(width, h))
	draw_rect(r.grow(1.0), Color(0.11, 0.09, 0.13, 0.85))
	draw_rect(Rect2(r.position, Vector2(r.size.x * ratio, r.size.y)), col)
	draw_rect(Rect2(r.position, Vector2(r.size.x * ratio, r.size.y * 0.4)), Color(1, 1, 1, 0.25))

func _draw_enemy(e: RogueEnemy, p: Vector2) -> void:
	var sc := _enemy_scale(e.max_hp)
	var frame := int(_t * 9.0 + e.id) % 4
	var hopping := absf(sin(_t * 9.0 * PI * 0.25 * 2.0 + e.id))
	var flipped := false
	if e.idx + 1 < e.road.size():
		var dx: int = e.road[e.idx + 1].x - e.road[e.idx].x
		flipped = dx < 0
	var variant := e.id % 3
	_spr("fx/shadow", p + Vector2(0, 7 * sc), Vector2(0.55 * sc, 0.55 * sc))
	var name: String = _N_FLASH[frame] if _flash.has(e.id) else _N_ENEMY[variant][frame]
	var body := p + Vector2(0, -3 * sc - hopping * 0.8)
	_spr(name, body, Vector2((-1.0 if flipped else 1.0) * sc, sc))
	if e.hp < e.max_hp:
		_draw_bar(p + Vector2(0, -17 * sc), 18.0, clampf(float(e.hp) / float(maxi(e.max_hp, 1)), 0.0, 1.0),
			Color(0.45, 0.9, 0.45), 3.0)

func _add_glow(pos: Vector2, color: Color, sc: float) -> void:
	_glow_pos.append(pos)
	_glow_col.append(color)
	_glow_scale.append(sc)

## Sprite-Name (def_id, tier); unbekannte def_ids (neue Shop-Eintraege) werden einmalig nachgetragen.
static func _building_name(def_id: String, tier: int) -> String:
	if not _N_BUILDING.has(def_id):
		var a := PackedStringArray()
		for t in 4:
			a.append("building/%s/%d" % [def_id, t])
		_N_BUILDING[def_id] = a
	return _N_BUILDING[def_id][tier]

func _draw_building(b: RogueBuilding, p: Vector2, selected: bool) -> void:
	var tier := Art.tier(b.level)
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
	_spr(_building_name(b.def_id, tier), sprite_center, Vector2(sx, sy))
	if b is RogueTower:
		var t := b as RogueTower
		var rc: float = _recoil.get(b.id, 0.0)
		if t.mode == "single":
			var ang: float = _aim.get(b.id, -PI * 0.5)
			var hp := p + Vector2(0, -17) - Vector2.from_angle(ang) * (2.5 * rc)
			_spr(_N_HEAD_SINGLE[tier], hp, Vector2.ONE, Color.WHITE, ang)
		else:
			var bob := sin(_t * 2.5 + b.id) * 1.2
			var s := 1.0 + 0.22 * rc
			var hp := p + Vector2(0, -21 + bob)
			_spr(_N_HEAD_AREA[tier], hp, Vector2(s, s))
			_add_glow(hp, Color(1.0, 0.55, 0.2, 0.55 + 0.3 * rc), 0.9 + 0.5 * rc)
	else:
		var u := b as RogueUtility
		if u.produces == "exp":
			var cy := p + Vector2(0, -22)
			_add_glow(cy, Color(0.7, 0.4, 1.0, 0.45 + 0.15 * sin(_t * 3.0 + b.id) + 0.3 * pop), 1.0 + 0.3 * tier)
		elif tier >= 3:
			_add_glow(p + Vector2(0, -22), Color(1.0, 0.85, 0.3, 0.3), 1.0)
	for i in mini(b.level, 8):   # Stufenpunkte
		var q := p + Vector2(-13 + i * 3.6, 15)
		draw_circle(q, 1.7, Color(0.11, 0.09, 0.13))
		draw_circle(q, 1.1, Color(1.0, 0.9, 0.35))
	if selected:
		var pulse := 0.5 + 0.5 * sin(_t * 4.0)
		draw_rect(Rect2(p - Vector2(TILE, TILE) * 0.5, Vector2(TILE, TILE)).grow(2), Color(1, 1, 1, 0.55 + 0.35 * pulse), false, 2.0)
		if b is RogueTower:
			var r := fx_to_px((b as RogueTower).range_fx)
			draw_circle(p, r, Color(1, 1, 1, 0.06))
			draw_arc(p, r, 0.0, TAU, 72, Color(1, 1, 1, 0.5), 2.0, true)

func _draw_ghost(w: RogueSimWorld) -> void:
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
				_fx.draw_line(e["from"], e["to"], Color(0.45, 0.7, 1.0, 0.45 * a), 7.0, true)
				_fx.draw_line(e["from"], e["to"], Color(0.85, 0.95, 1.0, a), 2.2, true)
				_fx.draw_texture_rect_region(atlas, Rect2(e["from"] - glow.size * 0.3, glow.size * 0.6), glow, Color(0.6, 0.8, 1.0, a))
			"levelup":
				var k: float = 1.0 - a
				var rr := 18.0 + 120.0 * (1.0 - pow(1.0 - k, 3.0))
				_fx.draw_arc(e["pos"], rr, 0.0, TAU, 64, Color(0.75, 0.55, 1.0, 0.6 * a), 4.0, true)
				_fx.draw_arc(e["pos"], rr * 0.8, 0.0, TAU, 64, Color(1.0, 0.9, 0.5, 0.35 * a), 2.0, true)
			"spark":
				var f := mini(3, int(float(e["age"]) / float(e["ttl"]) * 4.0))
				var r := Art.region("fx/spark/%d" % f)
				_fx.draw_texture_rect_region(atlas, Rect2(e["pos"] - r.size * 0.5, r.size), r, Color(1, 1, 1, 1.0))
			"explosion":
				var f := mini(5, int(float(e["age"]) / float(e["ttl"]) * 6.0))
				var r := Art.region("fx/explosion/%d" % f)
				var s: float = maxf(0.6, float(e["radius"]) / 30.0)
				_fx.draw_texture_rect_region(atlas, Rect2(e["pos"] - r.size * 0.5 * s, r.size * s), r, Color(1, 1, 1, 0.9))
