class_name MapGen
extends RefCounted
## Seedbasierter Kartengenerator (CORE_IDEA.md): Basis zufällig, mehrere zufällige Straßen vom
## Rand zur Basis, die einander nie seitlich berühren (nur an der Basis laufen sie zusammen).
## Jede Straße endet an einer anderen Seitennachbarkachel der Basis => max. 4 Straßen.
## Nur Integer-Mathe, RNG-Stream "mapgen" => deterministisch (ADR-0004/0008).

const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const MAX_ATTEMPTS := 200

## Ergebnis: {"base": Vector2i, "roads": Array[Array[Vector2i]]} (Straße: Rand -> ... -> Basis, Basis als letzte Kachel)
static func generate(rng: RngStreams, width: int, height: int, road_count: int, margin: int) -> Dictionary:
	road_count = clampi(road_count, 1, 4)
	for attempt in MAX_ATTEMPTS:
		var res := _attempt(rng, width, height, road_count, margin)
		if not res.is_empty():
			return res
	push_error("MapGen: keine gültige Karte gefunden")
	return {}

static func _attempt(rng: RngStreams, w: int, h: int, road_count: int, margin: int) -> Dictionary:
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

	var forbidden := {}   # Kacheln fertiger Straßen + deren Seitennachbarn
	var roads: Array = []
	for r in road_count:
		var target := targets[r]
		var blocked := forbidden.duplicate()
		blocked[base] = true
		for k in range(r + 1, road_count):  # spätere Ziele samt Seitennachbarn freihalten
			blocked[targets[k]] = true
			for d in DIRS:
				blocked[targets[k] + d] = true
		if blocked.has(target):
			return {}
		var start := _pick_start(rng, w, h, blocked)
		if start.x < 0:
			return {}
		var salt := rng.next_u32("mapgen")
		var path := _dijkstra(w, h, start, target, blocked, salt)
		if path.is_empty():
			return {}
		for c in path:
			forbidden[c] = true
			for d in DIRS:
				forbidden[c + d] = true
		path.append(base)
		roads.append(path)
	return {"base": base, "roads": roads}

static func _pick_start(rng: RngStreams, w: int, h: int, blocked: Dictionary) -> Vector2i:
	for i in 40:
		var side := rng.range_int("mapgen", 4)
		var c: Vector2i
		match side:
			0: c = Vector2i(0, rng.between("mapgen", 1, h - 2))
			1: c = Vector2i(w - 1, rng.between("mapgen", 1, h - 2))
			2: c = Vector2i(rng.between("mapgen", 1, w - 2), 0)
			_: c = Vector2i(rng.between("mapgen", 1, w - 2), h - 1)
		if not blocked.has(c):
			return c
	return Vector2i(-1, -1)

static func _cell_cost(c: Vector2i, salt: int) -> int:
	var hsh := ((c.x * 73856093) ^ (c.y * 19349663) ^ (salt * 83492791)) & 0x7FFFFFFF
	return 10 + hsh % 80

static func _dijkstra(w: int, h: int, start: Vector2i, target: Vector2i, blocked: Dictionary, salt: int) -> Array[Vector2i]:
	var n := w * h
	var dist := PackedInt64Array()
	dist.resize(n)
	dist.fill(-1)
	var parent := PackedInt32Array()
	parent.resize(n)
	parent.fill(-1)
	var heap := PackedInt64Array()  # Schlüssel = dist * 65536 + index (eindeutig => deterministisch)
	var si := start.y * w + start.x
	dist[si] = 0
	_heap_push(heap, si)
	var ti := target.y * w + target.x
	while heap.size() > 0:
		var key := _heap_pop(heap)
		var d := key >> 16
		var ci := key & 0xFFFF
		if d != dist[ci]:
			continue
		if ci == ti:
			break
		var cx := ci % w
		var cy := ci / w
		for dir in DIRS:
			var nx := cx + dir.x
			var ny := cy + dir.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var nc := Vector2i(nx, ny)
			if blocked.has(nc):
				continue
			var ni := ny * w + nx
			var nd := d + _cell_cost(nc, salt)
			if dist[ni] < 0 or nd < dist[ni]:
				dist[ni] = nd
				parent[ni] = ci
				_heap_push(heap, nd * 65536 + ni)
	var out: Array[Vector2i] = []
	if dist[ti] < 0:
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
