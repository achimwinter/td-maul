class_name TerrainView
extends Node2D
## Boden: TileMapLayer (Gras-Varianten, Weg-Autotiling nach 4-Bit-Nachbarmaske, Burghof) + Deko-Layer mit Wind-Shader.
## Nur Darstellung; liest MapDef. Atlas-Layout siehe docs/ART.md.

const T := 32
const TERRAIN := "res://assets/tiles/terrain.png"
const DECOR := "res://assets/tiles/decor.png"
const WIND := "res://assets/shaders/wind.gdshader"
const GRASS_VARIANTS := 8

var _ground: TileMapLayer
var _decor: TileMapLayer

func build(m: MapDef) -> void:
	for c in get_children():
		c.queue_free()
	var seed_v := m.goal.x * 131 + m.goal.y * 7
	_ground = TileMapLayer.new()
	_ground.tile_set = _make_tileset(TERRAIN, 16, 3)
	_ground.rendering_quadrant_size = 64   # grosse Quadranten: ganze Karte ist sichtbar, weniger Canvas-Items/Draw-Calls
	_ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_ground)
	for y in m.height:
		for x in m.width:
			var c := Vector2i(x, y)
			_ground.set_cell(c, 0, _ground_tile(m, c, seed_v))
	_build_decor(m, seed_v)

func _make_tileset(path: String, cols: int, rows: int, padding := true) -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	var src := TileSetAtlasSource.new()
	src.texture = load(path)
	src.texture_region_size = Vector2i(T, T)
	src.use_texture_padding = padding
	for y in rows:
		for x in cols:
			src.create_tile(Vector2i(x, y))
	ts.add_source(src, 0)
	return ts

func _is_path(m: MapDef, c: Vector2i) -> bool:
	return m.is_zone(c)

## Maske N=1, O=2, S=4, W=8. Kartenrand zählt für Straßenkacheln am Rand als Verbindung (Straße kommt vom Rand).
func road_mask(m: MapDef, c: Vector2i) -> int:
	var mask := 0
	var dirs := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for i in 4:
		var n: Vector2i = c + dirs[i]
		if _is_path(m, n) or (not m.in_bounds(n)):
			mask |= 1 << i
	return mask

func _ground_tile(m: MapDef, c: Vector2i, seed_v: int) -> Vector2i:
	if c == m.goal:
		return Vector2i(0, 2)
	if m.is_zone(c):
		return Vector2i(road_mask(m, c), 1)
	return Vector2i(clampi(int(_vnoise(c.x, c.y, seed_v) * GRASS_VARIANTS), 0, GRASS_VARIANTS - 1), 0)

static func _hash(x: int, y: int, s: int) -> float:
	return float(((x * 73856093) ^ (y * 19349663) ^ (s * 83492791)) & 0xffff) / 65535.0

## Weiches Wertrauschen (Gitter 5x5 Kacheln) -> zusammenhängende Wiesenflecken statt Schachbrett.
static func _vnoise(x: int, y: int, s: int) -> float:
	var fx := float(x) / 5.0
	var fy := float(y) / 5.0
	var ix := floori(fx)
	var iy := floori(fy)
	var tx := smoothstep(0.0, 1.0, fx - ix)
	var ty := smoothstep(0.0, 1.0, fy - iy)
	var a := lerpf(_hash(ix, iy, s), _hash(ix + 1, iy, s), tx)
	var b := lerpf(_hash(ix, iy + 1, s), _hash(ix + 1, iy + 1, s), tx)
	return lerpf(a, b, ty)

func _build_decor(m: MapDef, seed_v: int) -> void:
	_decor = TileMapLayer.new()
	# kein Texture-Padding: UV.y des Streifens (0 oben .. 1 unten) wird vom Wind-Shader gebraucht
	_decor.tile_set = _make_tileset(DECOR, Art.decor_names().size(), 1, false)
	_decor.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_decor.rendering_quadrant_size = 64
	var mat := ShaderMaterial.new()
	mat.shader = load(WIND)
	_decor.material = mat
	add_child(_decor)
	var names: Array = Art.decor_names()
	for y in m.height:
		for x in m.width:
			var c := Vector2i(x, y)
			if _is_path(m, c):
				continue
			var r := _hash(x, y, seed_v + 99)
			var pick := ""
			if r < 0.075:
				pick = ["tuft_a", "tuft_b", "tuft_c"][int(r * 1000) % 3]
			elif r < 0.095:
				pick = ["flower_red", "flower_yellow", "flower_white"][int(r * 10000) % 3]
			elif r < 0.103:
				pick = "rocks"
			elif r < 0.109:
				pick = "mushrooms"
			elif r < 0.117:
				pick = "bush"
			if pick != "":
				_decor.set_cell(c, 0, Vector2i(names.find(pick), 0))
