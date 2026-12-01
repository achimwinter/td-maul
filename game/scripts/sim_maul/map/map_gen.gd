class_name MapGen
extends RefCounted
## Platziert die Checkpoints seed-deterministisch (RngStreams "mapgen"): je Checkpoint eine Kachel
## in seiner Zufallsregion (rules.map.checkpoint_regions, Reihenfolge = Besuchsreihenfolge).
## Spawn und Ziel sind fest (rules.map). Nur Integer-Mathe (ADR-0004/0008).

## Ergebnis: {"spawn", "goal", "checkpoints": Array[Vector2i]}.
static func generate(rng: RngStreams, m: Dictionary) -> Dictionary:
	var cps: Array[Vector2i] = []
	for r in m["checkpoint_regions"]:
		var x := rng.between("mapgen", r[0], r[2])
		var y := rng.between("mapgen", r[1], r[3])
		cps.append(Vector2i(x, y))
	return {"spawn": Vector2i(m["spawn"][0], m["spawn"][1]), "goal": Vector2i(m["goal"][0], m["goal"][1]),
		"checkpoints": cps}

## Natuerliche Felsen (PO-Wunsch, wie im Warcraft-3-Original: Spielbereiche mit festen Engstellen): `rocks.walls` Felsmauern
## (waagerecht/senkrecht, Laenge wall_min..wall_max, mit einer Luecke `gap` = Engstelle) und `rocks.blobs` Felsbrocken
## (bis blob_max x blob_max). Eigener RNG-Stream "rocks". Zonen bleiben frei. Wird der Weg Spawn -> Checkpoints -> Ziel
## versperrt, werden die zuletzt erzeugten Formen entfernt, bis er existiert (immer erfuellbar, da ohne Felsen ein Weg besteht).
## Ergebnis: Bytefeld (1 = Fels), Index y * width + x. Nur Integer-Mathe.
static func rocks(rng: RngStreams, m: Dictionary, zone: PackedByteArray, spawn: Vector2i, targets: Array[Vector2i]) -> PackedByteArray:
	var w: int = m["width"]
	var h: int = m["height"]
	var out := PackedByteArray()
	out.resize(w * h)
	out.fill(0)
	var cfg: Dictionary = m.get("rocks", {})
	if cfg.is_empty():
		return out
	var shapes: Array = []   # je Form: Array[int] (Zellindizes)
	for i in int(cfg["walls"]):
		var cells: Array[int] = []
		var horizontal := rng.range_int("rocks", 2) == 0
		var length := rng.between("rocks", cfg["wall_min"], cfg["wall_max"])
		var gap_at := rng.between("rocks", 1, maxi(1, length - int(cfg["gap"]) - 1))
		var x0 := rng.between("rocks", 0, w - 1 - (length if horizontal else 0))
		var y0 := rng.between("rocks", 0, h - 1 - (0 if horizontal else length))
		for k in length:
			if k >= gap_at and k < gap_at + int(cfg["gap"]):
				continue
			var cx := x0 + (k if horizontal else 0)
			var cy := y0 + (0 if horizontal else k)
			if cx < w and cy < h and zone[cy * w + cx] == 0:
				cells.append(cy * w + cx)
		shapes.append(cells)
	for i in int(cfg["blobs"]):
		var cells: Array[int] = []
		var bw := rng.between("rocks", 1, cfg["blob_max"])
		var bh := rng.between("rocks", 1, cfg["blob_max"])
		var bx := rng.between("rocks", 0, w - bw)
		var by := rng.between("rocks", 0, h - bh)
		for yy in range(by, by + bh):
			for xx in range(bx, bx + bw):
				if zone[yy * w + xx] == 0:
					cells.append(yy * w + xx)
		shapes.append(cells)
	var n := shapes.size()
	while true:
		out.fill(0)
		for i in n:
			for c in shapes[i]:
				out[c] = 1
		if _connected(w, h, out, spawn, targets) or n == 0:
			break
		n -= 1
	return out

static func _connected(w: int, h: int, solid: PackedByteArray, spawn: Vector2i, targets: Array[Vector2i]) -> bool:
	var from := spawn
	for t in targets:
		var f := Pathing.flowfield(w, h, solid, t)
		if f[from.y * w + from.x] < 0:
			return false
		from = t
	return true
