class_name MapDef
extends RefCounted
## Karte: Raster mit Pfad aus Wegpunkten (Zellen). Positionen in Fixed-Point (Zellmitte).

var width: int
var height: int
var waypoints: Array[Vector2i] = []   ## Eckpunkte des Pfads
var _path_cells := {}                 ## Vector2i -> true
var _blocked := {}

static func from_data(d: Dictionary) -> MapDef:
	var m := MapDef.new()
	m.width = d["width"]
	m.height = d["height"]
	for p in d["path"]:
		m.waypoints.append(Vector2i(p[0], p[1]))
	for b in d.get("blocked", []):
		m._blocked[Vector2i(b[0], b[1])] = true
	m._rasterize_path()
	return m

func _rasterize_path() -> void:
	for i in waypoints.size() - 1:
		var a := waypoints[i]
		var b := waypoints[i + 1]
		var step := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
		var c := a
		_path_cells[c] = true
		while c != b:
			c += step
			_path_cells[c] = true

func is_path(cell: Vector2i) -> bool:
	return _path_cells.has(cell)

func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height

func is_buildable(cell: Vector2i) -> bool:
	return in_bounds(cell) and not _path_cells.has(cell) and not _blocked.has(cell)

## Mittelpunkt der Zelle in Fixed-Point.
static func cell_center(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x * Fx.ONE + Fx.ONE / 2, cell.y * Fx.ONE + Fx.ONE / 2)
