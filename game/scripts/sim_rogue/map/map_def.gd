class_name RogueMapDef
extends RefCounted
## Spielfeld: Raster, Basis, Straßen (Kachellisten Rand -> Basis). Positionen in Fixed-Point (Kachelmitte).

var width: int
var height: int
var base: Vector2i
var roads: Array = []        ## Array[Array[Vector2i]]; letzte Kachel jeder Straße = Basis
var is_fallback := false     ## true: Kreuz-Karte statt Zufallskarte (Suche erfolglos)
var _fingerprint := 0         ## Cache fuer fingerprint()
var _road_cells := {}        ## Vector2i -> Straßenindex

## Schlägt nie fehl: ungültige Maße werden begrenzt, bei erfolgloser Suche greift RogueMapGen.fallback
## (`is_fallback` = true; push_warning, RogueSimWorld meldet zusätzlich das Event "map_fallback").
static func generate(rng: RngStreams, w: int, h: int, road_count: int, margin: int) -> RogueMapDef:
	return from_gen(RogueMapGen.generate(rng, w, h, road_count, margin))

## Baut die Karte aus einem RogueMapGen-Ergebnis (auch `RogueMapGen.fallback`).
static func from_gen(g: Dictionary) -> RogueMapDef:
	var m := RogueMapDef.new()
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

## Pruefsumme ueber Masse, Basis und alle Strassen (Zelle fuer Zelle). Einmal berechnet, danach gecacht
## (Karte aendert sich nach generate() nicht). Fliesst in den State-Hash ein (#112).
func fingerprint() -> int:
	if _fingerprint == 0:
		var h := StateHash.new()
		h.add_all([width, height, base.x, base.y, roads.size()])
		for r in roads:
			h.add(r.size())
			for c in r:
				h.add(c.x)
				h.add(c.y)
		_fingerprint = h.value()
		if _fingerprint == 0:
			_fingerprint = 1
	return _fingerprint

func is_road(cell: Vector2i) -> bool:
	return _road_cells.has(cell)

func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height

func is_buildable(cell: Vector2i) -> bool:
	return in_bounds(cell) and cell != base and not _road_cells.has(cell)

## Mittelpunkt der Kachel in Fixed-Point.
static func cell_center(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x * Fx.ONE + Fx.ONE / 2, cell.y * Fx.ONE + Fx.ONE / 2)
