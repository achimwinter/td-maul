class_name MapDef
extends RefCounted
## Spielfeld: Raster, Basis, Straßen (Kachellisten Rand -> Basis). Positionen in Fixed-Point (Kachelmitte).

var width: int
var height: int
var base: Vector2i
var roads: Array = []        ## Array[Array[Vector2i]]; letzte Kachel jeder Straße = Basis
var is_fallback := false     ## true: Kreuz-Karte statt Zufallskarte (Suche erfolglos)
var _road_cells := {}        ## Vector2i -> Straßenindex

## Schlägt nie fehl: ungültige Maße werden begrenzt, bei erfolgloser Suche greift MapGen.fallback.
static func generate(rng: RngStreams, w: int, h: int, road_count: int, margin: int, progress := Callable()) -> MapDef:
	var g := MapGen.generate(rng, w, h, road_count, margin, progress)
	var m := MapDef.new()
	m.width = g["width"]
	m.height = g["height"]
	m.is_fallback = g["fallback"]
	m.base = g["base"]
	m.roads = g["roads"]
	for i in m.roads.size():
		for c in m.roads[i]:
			if c != m.base:
				m._road_cells[c] = i
	return m

func is_road(cell: Vector2i) -> bool:
	return _road_cells.has(cell)

func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height

func is_buildable(cell: Vector2i) -> bool:
	return in_bounds(cell) and cell != base and not _road_cells.has(cell)

## Mittelpunkt der Kachel in Fixed-Point.
static func cell_center(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x * Fx.ONE + Fx.ONE / 2, cell.y * Fx.ONE + Fx.ONE / 2)
