class_name HeroMap
extends RefCounted
## Geometrie des Hero-Modus (docs/design/HERO_LINE_WARS_VORSCHLAEGE.md): je Team eine Zone (verschobene Kopie), je Spieler
## eine Lane (achsenparallel), danach gemeinsamer Weg zur Teambasis. Alle Koordinaten in Zentikacheln (Ganzzahlen).

var tile := 100
var zone_w := 0
var zone_h := 0
var offset_x := 0
var lane_paths: Array = []      ## [lane] -> Array[Vector2i] (Lane + gemeinsamer Weg, Zone 0, in Zentikacheln)
var lane_len: Array[int] = []   ## Gesamtlaenge je Lane
var base := Vector2i.ZERO       ## Teambasis (Zone 0)
var spawn := Vector2i.ZERO      ## Heldenspawn (Zone 0)

static func data_error(m) -> String:
	if not m is Dictionary:
		return "rules.map fehlt"
	for k in ["tile", "zone_w", "zone_h", "team_offset_x"]:
		if not (m.get(k) is int and m[k] >= 1 and m[k] <= 100000):
			return "rules.map.%s fehlt/ungueltig" % k
	var lanes = m.get("lanes")
	if not (lanes is Array and lanes.size() >= 1 and lanes.size() <= 4):
		return "rules.map.lanes fehlt/ungueltig"
	var shared = m.get("shared")
	if not (shared is Array and shared.size() >= 2):
		return "rules.map.shared fehlt/ungueltig"
	for lane in lanes:
		var pts: Array = []
		if not (lane is Array and lane.size() >= 2):
			return "rules.map.lanes: Lane braucht >= 2 Punkte"
		pts.append_array(lane)
		var e := _path_error(pts, m)
		if e != "":
			return e
		if lane.back() != shared[0]:
			return "rules.map: Lane endet nicht am Anfang des gemeinsamen Wegs"
	var e2 := _path_error(shared, m)
	if e2 != "":
		return e2
	for k in ["base", "hero_spawn"]:
		if not _pt_ok(m.get(k), m):
			return "rules.map.%s fehlt/ausserhalb" % k
	return ""

static func _pt_ok(p, m: Dictionary) -> bool:
	return p is Array and p.size() == 2 and p[0] is int and p[1] is int \
		and p[0] >= 0 and p[0] <= m["zone_w"] and p[1] >= 0 and p[1] <= m["zone_h"]

## Punkte im Gebiet und jede Strecke achsenparallel und nicht leer.
static func _path_error(pts: Array, m: Dictionary) -> String:
	for i in pts.size():
		if not _pt_ok(pts[i], m):
			return "rules.map: Punkt ausserhalb der Zone"
		if i > 0:
			var a: Array = pts[i - 1]
			var b: Array = pts[i]
			if not ((a[0] == b[0]) != (a[1] == b[1])):
				return "rules.map: Strecken muessen achsenparallel und nicht leer sein"
	return ""

func setup(m: Dictionary) -> void:
	tile = m["tile"]
	zone_w = m["zone_w"] * tile
	zone_h = m["zone_h"] * tile
	offset_x = m["team_offset_x"] * tile
	lane_paths.clear()
	lane_len.clear()
	for lane in m["lanes"]:
		var pts: Array[Vector2i] = []
		for p in lane:
			pts.append(Vector2i(p[0] * tile, p[1] * tile))
		for i in range(1, m["shared"].size()):
			var q: Array = m["shared"][i]
			pts.append(Vector2i(q[0] * tile, q[1] * tile))
		lane_paths.append(pts)
		var n := 0
		for i in range(1, pts.size()):
			n += absi(pts[i].x - pts[i - 1].x) + absi(pts[i].y - pts[i - 1].y)
		lane_len.append(n)
	base = Vector2i(m["base"][0] * tile, m["base"][1] * tile)
	spawn = Vector2i(m["hero_spawn"][0] * tile, m["hero_spawn"][1] * tile)

func lane_count() -> int:
	return lane_paths.size()

## Punkt der Lane `lane` im Abstand `d` vom Start (Zone 0); hinter dem Ende = Endpunkt.
func point_at(lane: int, d: int) -> Vector2i:
	var pts: Array = lane_paths[lane]
	var rest := maxi(d, 0)
	for i in range(1, pts.size()):
		var a: Vector2i = pts[i - 1]
		var b: Vector2i = pts[i]
		var seg := absi(b.x - a.x) + absi(b.y - a.y)
		if rest <= seg:
			return Vector2i(a.x + signi(b.x - a.x) * rest, a.y + signi(b.y - a.y) * rest)
		rest -= seg
	return pts.back()

## Zonen-Versatz fuer Team `t` in x.
func team_dx(t: int) -> int:
	return t * offset_x
