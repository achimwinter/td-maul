class_name HeroView
extends Node2D
## Zeichnet die Hero-Sim (nur lesend, ADR-0005/0026): je Team eine Zone mit Lanes, Basis und Heldenspawn, gesendete Einheiten
## und die Helden mit Leisten, dazu Effekte aus den Sim-Ereignissen (`runner.events`). Zentikacheln -> Pixel nur hier.
## Alles per `_draw` (keine Sprites in H2), damit die Ansicht ohne Atlas-Eintraege auskommt.

const TILE := 32.0
const K := TILE / 100.0                  ## Pixel je Zentikachel
const S := 2.0                           ## Darstellungsfaktor: Figuren/Schrift sind groesser als ihre Sim-Groesse (Zone passt ganz ins Bild)
const LANE_W := 3.0 * TILE
const TEAM_COLORS: Array[Color] = [Color("5aa0ff"), Color("ff6a5a"), Color("6bd36b"), Color("e0b040")]
const HERO_COLORS := {"archmage": Color("62d6e8"), "blademaster": Color("f08a3c"), "paladin": Color("f0d060"), "ranger": Color("7bd05a")}
## Einheiten: [Farbe, Radius in Pixeln]; unbekannte Typen bekommen eine Standardoptik.
const UNIT_LOOK := {
	"scout": [Color("e8e07a"), 7.0], "soldier": [Color("b8c4d6"), 9.0], "archer": [Color("7bd05a"), 9.0],
	"knight": [Color("8fa2c0"), 11.0], "mage": [Color("b07af0"), 10.0], "wyvern": [Color("e05a5a"), 12.0],
	"golem": [Color("a07850"), 15.0], "titan": [Color("7a2e2e"), 19.0],
}

var runner: LevelRunner
var sim_world: HeroWorld:
	get: return runner.sim as HeroWorld
var armed := -1                          ## Controller: scharf gestellte Zielfaehigkeit (-1 keine)
var mouse_world := Vector2i(-1, -1)      ## Controller: Mausposition in Weltkoordinaten (Zentikacheln)

var _effects: Array = []                 ## {kind ring|spark|popup, pos, r, age, ttl, color, text}
var _seen: Dictionary = {}               ## Einheiten-id -> [Pixelposition, Typ-Index] (fuer Tod-Effekte)
var _base_flash: Dictionary = {}         ## Team -> Restzeit Basistreffer-Blitz
var _t := 0.0
var _reduce := false

func setup(p_runner: LevelRunner) -> void:
	runner = p_runner
	z_index = 0
	_reduce = bool(Settings.get_value("reduce_effects"))

static func px(v: int) -> float:
	return float(v) * K

static func to_world(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x / K), roundi(p.y / K))

## Gesamte Karte in Pixeln (alle Teamzonen nebeneinander).
func map_rect() -> Rect2:
	var w := sim_world
	if w == null:
		return Rect2(0, 0, 3200, 1600)
	return Rect2(0, 0, px(w.map.team_dx(maxi(w.team_count() - 1, 0)) + w.map.zone_w), px(w.map.zone_h))

func zone_rect(team: int) -> Rect2:
	var w := sim_world
	return Rect2(px(w.map.team_dx(team)), 0, px(w.map.zone_w), px(w.map.zone_h))

func team_color(t: int) -> Color:
	return TEAM_COLORS[t % TEAM_COLORS.size()]

func _process(delta: float) -> void:
	var w := sim_world
	if w == null or not visible:
		return
	_t += delta
	_consume_events(w)
	_track_units(w)
	for e in _effects:
		e["age"] += delta
	_effects = _effects.filter(func(e): return e["age"] < e["ttl"])
	for t in _base_flash.keys():
		_base_flash[t] -= delta
		if _base_flash[t] <= 0.0:
			_base_flash.erase(t)
	queue_redraw()

func _track_units(w: HeroWorld) -> void:
	var live := {}
	for u in w.units:
		live[u.id] = true
		_seen[u.id] = [Vector2(px(u.x), px(u.y)), u.type_idx]
	for id in _seen.keys():
		if not live.has(id):
			_seen.erase(id)

func _add(kind: String, pos: Vector2, r: float, ttl: float, color: Color, text := "") -> void:
	if _effects.size() > 80:
		return
	_effects.append({"kind": kind, "pos": pos, "r": r, "age": 0.0, "ttl": ttl, "color": color, "text": text})

func _consume_events(w: HeroWorld) -> void:
	var local := runner.local_player
	for ev in runner.events:
		match ev["type"]:
			"ability_cast":
				var pos := w.players.find(ev["player"])
				if pos < 0:
					continue
				var h := w.heroes[pos]
				var ab: Dictionary = w.hero_def(pos)["abilities"][ev["index"]]
				var rank := maxi(h.ranks[ev["index"]], 1)
				var col: Color = HERO_COLORS.get(w.hero_ids[h.def_idx], Color.WHITE)
				match ab["kind"]:
					"blast":
						_add("ring", Vector2(px(ev["x"]), px(ev["y"])), px(HeroMath.rank_val(ab, "radius", rank)), 0.55, col)
					"nova":
						_add("ring", Vector2(px(h.x), px(h.y)), px(HeroMath.rank_val(ab, "radius", rank)), 0.55, col)
					"heal":
						_add("ring", Vector2(px(h.x), px(h.y)), 90.0, 0.7, Color("7dff9a"))
					"buff":
						_add("ring", Vector2(px(h.x), px(h.y)), 70.0, 0.7, Color("ffd866"))
			"unit_killed":
				var s = _seen.get(ev["id"])
				if s != null:
					_add("spark", s[0], 16.0, 0.3, Color("ffe9a0"))
					if ev["player"] == local and s[1] < w.unit_ids.size():
						_add("popup", s[0] + Vector2(-8, -18), 0.0, 0.9, UiTheme.GOLD, "+%d" % int(w.shop_defs[w.unit_ids[s[1]]]["bounty"]))
			"hero_died":
				var pos2 := w.players.find(ev["player"])
				if pos2 >= 0:
					_add("ring", Vector2(px(w.heroes[pos2].x), px(w.heroes[pos2].y)), 80.0, 0.8, Color("ff5050"))
			"hero_respawned":
				var pos3 := w.players.find(ev["player"])
				if pos3 >= 0:
					_add("ring", Vector2(px(w.heroes[pos3].x), px(w.heroes[pos3].y)), 80.0, 0.8, Color.WHITE)
			"hero_level":
				var pos4 := w.players.find(ev["player"])
				if pos4 >= 0:
					var hp4 := Vector2(px(w.heroes[pos4].x), px(w.heroes[pos4].y))
					_add("ring", hp4, 60.0, 0.9, Color("fff2c4"))
					if ev["player"] == local:
						_add("popup", hp4 + Vector2(-30, -46), 0.0, 1.4, Color("fff2c4"), tr("Stufe %d!") % int(ev["level"]))
			"base_hit":
				_base_flash[ev["team"]] = 0.5
				var bp := Vector2(px(w.map.base.x + w.map.team_dx(ev["team"])), px(w.map.base.y))
				_add("popup", bp + Vector2(-8, -60), 0.0, 1.0, Color("ff6a5a"), "-%d" % int(ev["leak"]))
				if ev["team"] == w.team_of(local):
					var cam := get_viewport().get_camera_2d()
					if cam != null and cam.has_method("add_shake"):
						cam.add_shake(0.3)
	runner.events.clear()

# --- Zeichnen ------------------------------------------------------------------------------------

func _draw() -> void:
	var w := sim_world
	if w == null:
		return
	for t in w.team_count():
		_draw_zone(w, t)
	_draw_units(w)
	_draw_heroes(w)
	_draw_local_overlay(w)
	_draw_effects()

func _font() -> Font:
	return ThemeDB.fallback_font

func _text(s: String, pos: Vector2, size: int, color: Color, center := true) -> void:
	var f := _font()
	var ext := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var p := pos - Vector2(ext.x * 0.5 if center else 0.0, 0.0)
	draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0.05, 0.05, 0.08, 0.9))
	draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _lane_points(w: HeroWorld, lane: int, team: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var dx := w.map.team_dx(team)
	for p in w.map.lane_paths[lane]:
		pts.append(Vector2(px(p.x + dx), px(p.y)))
	return pts

func _draw_zone(w: HeroWorld, t: int) -> void:
	var col := team_color(t)
	var r := zone_rect(t)
	draw_rect(r, Color(0.13, 0.17, 0.12).lerp(col, 0.07))
	var step := TILE * 4.0
	var gx := r.position.x
	while gx <= r.end.x:
		draw_line(Vector2(gx, r.position.y), Vector2(gx, r.end.y), Color(1, 1, 1, 0.035), 1.0)
		gx += step
	var gy := r.position.y
	while gy <= r.end.y:
		draw_line(Vector2(r.position.x, gy), Vector2(r.end.x, gy), Color(1, 1, 1, 0.035), 1.0)
		gy += step
	draw_rect(r, col, false, 8.0)
	var lanes_used := {}
	for pos in w.players.size():
		if w.team_of_pos(pos) == t:
			lanes_used[w.lane_of_pos(pos)] = w.players[pos]
	for lane in lanes_used:
		var pts := _lane_points(w, lane, t)
		draw_polyline(pts, Color(0.30, 0.24, 0.17), LANE_W + 8.0, true)
		draw_polyline(pts, Color(0.46, 0.38, 0.27), LANE_W, true)
		for p in pts:
			draw_circle(p, LANE_W * 0.5, Color(0.46, 0.38, 0.27))
		var start := pts[0]
		draw_circle(start, 30.0, Color(0.16, 0.12, 0.10))
		draw_arc(start, 30.0, 0.0, TAU, 24, col, 5.0)
		_text(tr("Spieler %d") % (int(lanes_used[lane]) + 1), start + Vector2(0, -44), 30, col)
	var spawn := Vector2(px(w.map.spawn.x + w.map.team_dx(t)), px(w.map.spawn.y))
	draw_arc(spawn, 46.0, 0.0, TAU, 28, Color(1, 1, 1, 0.3), 3.0)
	var b := Vector2(px(w.map.base.x + w.map.team_dx(t)), px(w.map.base.y))
	var alive := w.is_team_alive(t)
	var flash: float = _base_flash.get(t, 0.0)
	var bcol := col if alive else Color(0.4, 0.4, 0.4)
	draw_circle(b, 64.0, Color(0.1, 0.1, 0.14).lerp(Color(1, 0.3, 0.2), clampf(flash * 2.0, 0.0, 1.0)))
	draw_arc(b, 64.0, 0.0, TAU, 32, bcol, 8.0)
	draw_circle(b, 26.0, bcol)
	_text(tr("Basis") + (" %d" % w.team_lives[t] if alive else ""), b + Vector2(0, -80), 34, bcol)

func _unit_look(w: HeroWorld, u: HeroUnit) -> Array:
	var id := w.unit_ids[u.type_idx]
	return UNIT_LOOK.get(id, [Color.from_hsv(float(u.type_idx) / 8.0, 0.5, 0.9), 10.0])

func _draw_units(w: HeroWorld) -> void:
	for u in w.units:
		if not u.alive:
			continue
		var look := _unit_look(w, u)
		var p := Vector2(px(u.x), px(u.y))
		var r: float = look[1] * S
		var body: Color = look[0]
		if u.slow_until > w.tick:
			body = body.lerp(Color("6ab8ff"), 0.5)
		draw_circle(p, r, body)
		draw_arc(p, r, 0.0, TAU, 20, team_color(w.team_of(u.owner)), 3.0 * S)
		if u.stun_until > w.tick:
			_text("!", p + Vector2(0, -r - 10), 34, Color("ffe060"))
		if u.hp < u.hp_max:
			_bar(p + Vector2(-r, -r - 12), r * 2.0, 7.0, float(u.hp) / float(maxi(u.hp_max, 1)), Color("e05050"))

func _bar(origin: Vector2, width: float, height: float, frac: float, color: Color) -> void:
	draw_rect(Rect2(origin, Vector2(width, height)), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(origin, Vector2(width * clampf(frac, 0.0, 1.0), height)), color)

func _draw_heroes(w: HeroWorld) -> void:
	var local_pos := w.players.find(runner.local_player)
	for pos in w.players.size():
		var h := w.heroes[pos]
		var team := w.team_of_pos(pos)
		var tcol := team_color(team)
		var base_col: Color = HERO_COLORS.get(w.hero_ids[h.def_idx], Color.WHITE)
		var p := Vector2(px(h.x), px(h.y))
		if not h.alive:
			var sp := Vector2(px(w.map.spawn.x + w.map.team_dx(team)), px(w.map.spawn.y))
			draw_line(sp + Vector2(-20, -20), sp + Vector2(20, 20), Color(0.8, 0.8, 0.8, 0.8), 7.0)
			draw_line(sp + Vector2(-20, 20), sp + Vector2(20, -20), Color(0.8, 0.8, 0.8, 0.8), 7.0)
			_text("%d s" % HeroHudModel.secs(h.respawn_left), sp + Vector2(0, 50), 32, Color(0.9, 0.9, 0.9))
			continue
		if w.hero_invulnerable(pos):
			draw_circle(p, 46.0, Color(0.6, 0.9, 1.0, 0.35))
		elif h.buff_until > w.tick:
			draw_arc(p, 42.0, 0.0, TAU, 24, Color("ffd866"), 5.0)
		draw_circle(p, 30.0, base_col)
		draw_arc(p, 30.0, 0.0, TAU, 24, tcol, 7.0)
		if pos == local_pos:
			draw_arc(p, 40.0 + sin(_t * 5.0) * 2.0, 0.0, TAU, 28, Color.WHITE, 3.0)
		_text(str(h.level), p + Vector2(0, 11), 32, Color(0.1, 0.1, 0.12))
		var hp_max := w.hero_max_hp(pos)
		var mana_max := maxi(w.hero_max_mana(pos), 1)
		_bar(p + Vector2(-44, 38), 88.0, 10.0, float(h.hp) / float(maxi(hp_max, 1)), Color("5ad05a"))
		_bar(p + Vector2(-44, 49), 88.0, 7.0, float(h.mana) / float(mana_max), Color("5a8aff"))
		_text("S%d" % (w.players[pos] + 1), p + Vector2(0, -42), 28, tcol)

func _draw_local_overlay(w: HeroWorld) -> void:
	var pos := w.players.find(runner.local_player)
	if pos < 0:
		return
	var h := w.heroes[pos]
	if not h.alive:
		return
	var p := Vector2(px(h.x), px(h.y))
	draw_arc(p, px(int(w.hero_def(pos)["range"])), 0.0, TAU, 48, Color(1, 1, 1, 0.18), 3.0)
	if h.moving:
		var m := Vector2(px(h.mx), px(h.my))
		draw_line(p, m, Color(1, 1, 1, 0.25), 2.0)
		draw_arc(m, 16.0 + sin(_t * 8.0) * 3.0, 0.0, TAU, 16, Color(0.7, 1.0, 0.7, 0.9), 4.0)
	if armed >= 0:
		var ab: Dictionary = w.hero_def(pos)["abilities"][armed]
		var rank := maxi(h.ranks[armed], 1)
		draw_arc(p, px(int(ab["range"])), 0.0, TAU, 64, Color("ffd866"), 4.0)
		if mouse_world.x >= 0:
			var m2 := Vector2(px(mouse_world.x), px(mouse_world.y))
			var in_range := HeroMath.dist2(h.x, h.y, mouse_world.x, mouse_world.y) <= int(ab["range"]) * int(ab["range"])
			var c := Color("ffd866") if in_range else Color("ff6a5a")
			draw_arc(m2, px(HeroMath.rank_val(ab, "radius", rank)), 0.0, TAU, 40, c, 5.0)
			draw_circle(m2, 7.0, c)

func _draw_effects() -> void:
	for e in _effects:
		var f: float = e["age"] / e["ttl"]
		var c: Color = e["color"]
		match e["kind"]:
			"ring":
				draw_arc(e["pos"], maxf(e["r"] * (0.35 + 0.65 * f), 2.0), 0.0, TAU, 40, Color(c.r, c.g, c.b, 1.0 - f), 4.0)
				if f < 0.4:
					draw_circle(e["pos"], e["r"] * (0.35 + 0.65 * f), Color(c.r, c.g, c.b, 0.18 * (1.0 - f / 0.4)))
			"spark":
				if not _reduce:
					draw_circle(e["pos"], e["r"] * 1.6 * (1.0 - f * 0.5), Color(c.r, c.g, c.b, 0.8 * (1.0 - f)))
			"popup":
				if not _reduce:
					_text(e["text"], e["pos"] + Vector2(0, -40.0 * f), 30, Color(c.r, c.g, c.b, 1.0 - f * f))
