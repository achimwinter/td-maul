class_name RockLayer
extends Node2D
## Natuerliche Felsen als EIN Mesh (Vertexfarben, ein Draw-Call): vorher je Fels 3 Zeichenbefehle (Flaeche, Umriss, Licht) jeden Frame
## (ca. 150 Calls auf der Standardkarte, docs/PERF.md). Felsen sind nach Kartenerzeugung fix -> einmal bauen. Nur Darstellung.

var _mesh: ArrayMesh

func build(m: MapDef, tile: float) -> void:
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for y in m.height:
		for x in m.width:
			var c := Vector2i(x, y)
			if not m.is_rock(c):
				continue
			var p0 := Vector2(x, y) * tile
			var s := Vector2(tile, tile)
			var h := (x * 73856093) ^ (y * 19349663)
			var j := func(k: int) -> float: return float(((h >> k) & 7)) / 7.0 * 0.12
			var pts := PackedVector2Array([
				p0 + Vector2(s.x * (0.08 + j.call(0)), s.y * (0.20 + j.call(3))),
				p0 + Vector2(s.x * (0.45 + j.call(6)), s.y * (0.04 + j.call(9))),
				p0 + Vector2(s.x * (0.92 - j.call(12)), s.y * (0.18 + j.call(15))),
				p0 + Vector2(s.x * (0.96 - j.call(18)), s.y * (0.80 - j.call(21))),
				p0 + Vector2(s.x * (0.50 + j.call(2)), s.y * (0.96 - j.call(5))),
				p0 + Vector2(s.x * (0.06 + j.call(8)), s.y * (0.84 - j.call(11)))])
			var shade := 0.42 + float((h >> 4) & 7) / 7.0 * 0.08
			var body := Color(shade, shade * 0.98, shade * 1.04)
			_fan(verts, cols, idx, pts, body)
			var hl := Color(1, 1, 1, 0.14)   # Licht (obere Kante)
			_fan(verts, cols, idx, PackedVector2Array([pts[0], pts[1], pts[2], p0 + s * Vector2(0.5, 0.42)]), body.lerp(Color.WHITE, 0.14))
			var edge := Color(0.17, 0.17, 0.2, 0.9)
			for i in pts.size():   # Umriss: Quad je Kante, 1,5 px breit
				var a := pts[i]
				var b := pts[(i + 1) % pts.size()]
				var n := (b - a).orthogonal().normalized() * 0.75
				var base := verts.size()
				verts.append_array(PackedVector2Array([a - n, a + n, b + n, b - n]))
				for k in 4:
					cols.append(edge)
				idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	_mesh = null
	if verts.is_empty():
		queue_redraw()
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	queue_redraw()

## Konvexe-naeher Faecher um den Schwerpunkt.
static func _fan(verts: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array, pts: PackedVector2Array, col: Color) -> void:
	var c := Vector2.ZERO
	for p in pts:
		c += p
	c /= float(pts.size())
	var base := verts.size()
	verts.append(c)
	cols.append(col)
	for p in pts:
		verts.append(p)
		cols.append(col)
	for i in pts.size():
		idx.append_array(PackedInt32Array([base, base + 1 + i, base + 1 + (i + 1) % pts.size()]))

func _draw() -> void:
	if _mesh != null:
		draw_mesh(_mesh, null)
