class_name MapGen
extends RefCounted
## Seedbasierter Kartengenerator (CORE_IDEA.md): Basis zufällig, mehrere zufällige Straßen vom
## Rand zur Basis, die einander nie seitlich berühren (nur an der Basis laufen sie zusammen).
## Jede Straße endet an einer anderen Seitennachbarkachel der Basis => max. 4 Straßen.
## Nur Integer-Mathe, RNG-Stream "mapgen" => deterministisch (ADR-0004/0008).
##
## Performance (#40): Sperrkarten als PackedByteArray, A* mit konsistenter Heuristik (10 je Kachel =
## Mindestkosten) auf einem Suchfenster um Start/Ziel, Heap-Schlüssel mit dynamischer Bitbreite
## (beliebige Kartengrößen). Schlägt die Zufallssuche fehl, liefert `fallback` eine deterministische
## Kreuz-Karte - die Generierung scheitert also nie.

const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const MAX_ATTEMPTS := 200
const MIN_COST := 10          ## Untergrenze der Kachelkosten
const H_WEIGHT := 30          ## Heuristik-Gewicht je Kachel (> MIN_COST: gewichtetes A*, weniger Expansionen, Pfad nicht streng optimal)
const WINDOW_PAD := 14        ## Suchfenster: Bounding-Box von Start/Ziel plus Rand
const MIN_SIZE := 7

## Zuletzt benötigte Versuche (nur Diagnose/Benchmark, nicht Teil des Sim-Zustands).
static var last_attempts := 0

## Ergebnis: {"base", "roads": Array[Array[Vector2i]] (Rand -> ... -> Basis, Basis als letzte Kachel),
## "width", "height" (ggf. auf Mindestgröße angehoben), "fallback": bool}.
## `progress`: optionaler Callable(attempt:int, roads_done:int, road_count:int), z.B. für Ladebalken.
static func generate(rng: RngStreams, width: int, height: int, road_count: int, margin: int, progress := Callable()) -> Dictionary:
	width = maxi(width, MIN_SIZE)
	height = maxi(height, MIN_SIZE)
	road_count = clampi(road_count, 1, 4)
	var max_margin := (mini(width, height) - 1) / 2 - 1
	if margin < 1 or margin > max_margin:
		push_warning("MapGen: margin %d ausserhalb 1..%d, wird begrenzt" % [margin, max_margin])
		margin = clampi(margin, 1, max_margin)
	for attempt in MAX_ATTEMPTS:
		var res := _attempt(rng, width, height, road_count, margin, attempt, progress)
		if not res.is_empty():
			last_attempts = attempt + 1
			res["width"] = width
			res["height"] = height
			res["fallback"] = false
			return res
	push_warning("MapGen: keine Zufallskarte gefunden, nutze Fallback-Karte")
	last_attempts = MAX_ATTEMPTS
	return fallback(width, height, road_count)

## Deterministische Kreuz-Karte: Basis in der Mitte, gerade Straßen von den Rändern (links, oben, rechts, unten).
static func fallback(width: int, height: int, road_count: int) -> Dictionary:
	var base := Vector2i(width / 2, height / 2)
	var roads: Array = []
	for r in clampi(road_count, 1, 4):
		var d := DIRS[r]          # Laufrichtung Rand -> Basis: (1,0), (0,1), (-1,0), (0,-1)
		var start := [Vector2i(0, base.y), Vector2i(base.x, 0), Vector2i(width - 1, base.y), Vector2i(base.x, height - 1)][r] as Vector2i
		var path: Array[Vector2i] = []
		var c := start
		while c != base:
			path.append(c)
			c += d
		path.append(base)
		roads.append(path)
	return {"base": base, "roads": roads, "width": width, "height": height, "fallback": true}

static func _attempt(rng: RngStreams, w: int, h: int, road_count: int, margin: int, attempt: int, progress: Callable) -> Dictionary:
	var base := Vector2i(rng.between("mapgen", margin, w - 1 - margin), rng.between("mapgen", margin, h - 1 - margin))
	# Zielkacheln = Seitennachbarn der Basis, zufällig gemischt
	var targets: Array[Vector2i] = []
	for d in DIRS:
		targets.append(base + d)
	for i in range(targets.size() - 1, 0, -1):  # Fisher-Yates
		var j := rng.range_int("mapgen", i + 1)
		var tmp := targets[i]
		targets[i] = targets[j]
		targets[j] = tmp
	targets = targets.slice(0, road_count)

	var forbidden := PackedByteArray()   # Kacheln fertiger Straßen + deren Seitennachbarn
	forbidden.resize(w * h)
	var roads: Array = []
	for r in road_count:
		var target := targets[r]
		var blocked := forbidden.duplicate()
		_mark(blocked, w, h, base, false)
		for k in range(r + 1, road_count):  # spätere Ziele samt Seitennachbarn freihalten
			_mark(blocked, w, h, targets[k], true)
		if blocked[target.y * w + target.x] != 0:
			return {}
		var reach := _flood(w, h, target, blocked)   # nur von hier erreichbare Randkacheln taugen als Start
		var start := _pick_start(rng, w, h, reach)
		if start.x < 0:
			return {}
		var salt := rng.next_u32("mapgen")
		var path := _astar(w, h, start, target, blocked, salt)
		if path.is_empty():
			return {}
		for c in path:
			_mark(forbidden, w, h, c, true)
		path.append(base)
		roads.append(path)
		if progress.is_valid():
			progress.call(attempt, r + 1, road_count)
	return {"base": base, "roads": roads}

## Setzt die Kachel (und optional ihre 4 Seitennachbarn) in der Bitmap.
static func _mark(map: PackedByteArray, w: int, h: int, c: Vector2i, with_sides: bool) -> void:
	if c.x >= 0 and c.y >= 0 and c.x < w and c.y < h:
		map[c.y * w + c.x] = 1
	if with_sides:
		for d in DIRS:
			var n := c + d
			if n.x >= 0 and n.y >= 0 and n.x < w and n.y < h:
				map[n.y * w + n.x] = 1

## Erreichbarkeit vom Ziel aus (4er-Nachbarschaft, ohne gesperrte Kacheln): 1 = erreichbar.
static func _flood(w: int, h: int, target: Vector2i, blocked: PackedByteArray) -> PackedByteArray:
	var reach := PackedByteArray()
	reach.resize(w * h)
	var queue := PackedInt32Array()
	queue.resize(w * h)
	var head := 0
	var tail := 0
	var ti := target.y * w + target.x
	reach[ti] = 1
	queue[tail] = ti
	tail += 1
	while head < tail:
		var ci := queue[head]
		head += 1
		var cx := ci % w
		var cy := ci / w
		if cx + 1 < w and reach[ci + 1] == 0 and blocked[ci + 1] == 0:
			reach[ci + 1] = 1
			queue[tail] = ci + 1
			tail += 1
		if cy + 1 < h and reach[ci + w] == 0 and blocked[ci + w] == 0:
			reach[ci + w] = 1
			queue[tail] = ci + w
			tail += 1
		if cx > 0 and reach[ci - 1] == 0 and blocked[ci - 1] == 0:
			reach[ci - 1] = 1
			queue[tail] = ci - 1
			tail += 1
		if cy > 0 and reach[ci - w] == 0 and blocked[ci - w] == 0:
			reach[ci - w] = 1
			queue[tail] = ci - w
			tail += 1
	return reach

static func _pick_start(rng: RngStreams, w: int, h: int, reach: PackedByteArray) -> Vector2i:
	for i in 60:
		var side := rng.range_int("mapgen", 4)
		var c: Vector2i
		match side:
			0: c = Vector2i(0, rng.between("mapgen", 1, h - 2))
			1: c = Vector2i(w - 1, rng.between("mapgen", 1, h - 2))
			2: c = Vector2i(rng.between("mapgen", 1, w - 2), 0)
			_: c = Vector2i(rng.between("mapgen", 1, w - 2), h - 1)
		if reach[c.y * w + c.x] != 0:
			return c
	return Vector2i(-1, -1)

static func _cell_cost(x: int, y: int, salt: int) -> int:
	var hsh := ((x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)) & 0x7FFFFFFF
	return MIN_COST + hsh % 80

## A* über Kachelkosten (>= MIN_COST) mit Manhattan-Heuristik in einem Suchfenster. Der Heap-Schlüssel
## (f << bits | index) ist eindeutig => deterministisch, auch bei Gleichstand.
static func _astar(w: int, h: int, start: Vector2i, target: Vector2i, blocked: PackedByteArray, salt: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var n := w * h
	var bits := 1
	while (1 << bits) < n:
		bits += 1
	var imask := (1 << bits) - 1
	var salt_h := salt * 83492791
	var wx0 := maxi(0, mini(start.x, target.x) - WINDOW_PAD)
	var wx1 := mini(w - 1, maxi(start.x, target.x) + WINDOW_PAD)
	var wy0 := maxi(0, mini(start.y, target.y) - WINDOW_PAD)
	var wy1 := mini(h - 1, maxi(start.y, target.y) + WINDOW_PAD)
	var g := PackedInt32Array()
	g.resize(n)
	g.fill(-1)
	var parent := PackedInt32Array()
	parent.resize(n)
	parent.fill(-1)
	var heap := PackedInt64Array()
	var si := start.y * w + start.x
	var ti := target.y * w + target.x
	g[si] = 0
	_heap_push(heap, ((H_WEIGHT * (absi(start.x - target.x) + absi(start.y - target.y))) << bits) | si)
	while heap.size() > 0:
		var key := _heap_pop(heap)
		var ci := key & imask
		var cx := ci % w
		var cy := ci / w
		var cg := g[ci]
		var h_c := H_WEIGHT * (absi(cx - target.x) + absi(cy - target.y))
		if (key >> bits) != cg + h_c:
			continue   # veralteter Eintrag
		if ci == ti:
			break
		for dir in DIRS:
			var nx := cx + dir.x
			var ny := cy + dir.y
			if nx < wx0 or ny < wy0 or nx > wx1 or ny > wy1:
				continue
			var ni := ny * w + nx
			if blocked[ni] != 0:
				continue
			var ng := cg + MIN_COST + (((nx * 73856093) ^ (ny * 19349663) ^ salt_h) & 0x7FFFFFFF) % 80   # == _cell_cost, inline (Hotpath)
			if g[ni] < 0 or ng < g[ni]:
				g[ni] = ng
				parent[ni] = ci
				_heap_push(heap, ((ng + H_WEIGHT * (absi(nx - target.x) + absi(ny - target.y))) << bits) | ni)
	if g[ti] < 0:
		return out
	var cur := ti
	while cur != -1:
		out.append(Vector2i(cur % w, cur / w))
		cur = parent[cur]
	out.reverse()
	return out

static func _heap_push(heap: PackedInt64Array, v: int) -> void:
	heap.append(v)
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if heap[p] <= heap[i]:
			break
		var t := heap[p]
		heap[p] = heap[i]
		heap[i] = t
		i = p

static func _heap_pop(heap: PackedInt64Array) -> int:
	var top := heap[0]
	var last := heap[heap.size() - 1]
	heap.resize(heap.size() - 1)
	if heap.size() > 0:
		heap[0] = last
		var i := 0
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var m := i
			if l < heap.size() and heap[l] < heap[m]:
				m = l
			if r < heap.size() and heap[r] < heap[m]:
				m = r
			if m == i:
				break
			var t := heap[m]
			heap[m] = heap[i]
			heap[i] = t
			i = m
	return top
