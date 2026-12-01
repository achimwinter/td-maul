class_name AirIcon
extends RefCounted
## Symbol "greift Luft an" (Fluegel + Pfeil nach oben): als Polygone (fuer die Weltdarstellung) und als Textur (Knoepfe/Panel).
## Reine Darstellung, keine Sim-Zugriffe.

const COLOR := Color(0.55, 0.9, 1.0)
const OUTLINE := Color(0.05, 0.12, 0.2, 0.9)
static var _tex: ImageTexture

## Polygone des Symbols um den Mittelpunkt `c`, Halbgroesse `s` (Pixel): Pfeilspitze, Schaft, linker und rechter Fluegel.
static func polys(c: Vector2, s: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for raw in [
			[Vector2(0, -1), Vector2(-0.5, -0.15), Vector2(0.5, -0.15)],
			[Vector2(-0.14, -0.15), Vector2(0.14, -0.15), Vector2(0.14, 0.9), Vector2(-0.14, 0.9)],
			[Vector2(-0.2, 0.05), Vector2(-1.0, -0.5), Vector2(-0.85, 0.3), Vector2(-0.2, 0.6)],
			[Vector2(0.2, 0.05), Vector2(1.0, -0.5), Vector2(0.85, 0.3), Vector2(0.2, 0.6)]]:
		var pts := PackedVector2Array()
		for p in raw:
			pts.append(c + p * s)
		out.append(pts)
	return out

## 24x24-Textur des Symbols (einmal erzeugt, geteilt).
static func texture() -> ImageTexture:
	if _tex == null:
		var n := 24
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		var half := float(n) * 0.5 - 1.0
		var shapes := polys(Vector2(half + 1.0, half + 1.0), half)
		for y in n:
			for x in n:
				var pt := Vector2(x + 0.5, y + 0.5)
				for sp in shapes:
					if Geometry2D.is_point_in_polygon(pt, sp):
						img.set_pixel(x, y, COLOR)
						break
		_tex = ImageTexture.create_from_image(img)
	return _tex

## Kleines TextureRect mit dem Symbol (Knoepfe/Panel); `px` = Kantenlaenge.
static func make_rect(px: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = texture()
	r.custom_minimum_size = Vector2(px, px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
