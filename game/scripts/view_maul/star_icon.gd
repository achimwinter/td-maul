class_name StarIcon
extends RefCounted
## Stufenstern als Textur (einmal erzeugt): ersetzt je Stern ein Polygon + eine Polylinie (2 Draw-Calls je Stern, brachen das Batching)
## durch ein texturiertes Rechteck; alle Sterne einer Ansicht landen so in einem Batch. Reine Darstellung.

const N := 24              ## Pixel (entspricht SIZE Weltpixeln, 2x Aufloesung)
const SIZE := 12.0
const GOLD := Color(1.0, 0.86, 0.3)
const EDGE := Color(0.2, 0.12, 0.05, 0.9)
static var _tex: ImageTexture

static func _points(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + TAU * float(i) / 10.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	return pts

static func texture() -> ImageTexture:
	if _tex == null:
		var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
		var c := Vector2(N * 0.5, N * 0.5)
		var inner := _points(c, 4.2 * 2.0)
		var outer: PackedVector2Array = Geometry2D.offset_polygon(inner, 1.6)[0]
		for y in N:
			for x in N:
				var cov_in := 0
				var cov_out := 0
				for sy in 2:
					for sx in 2:
						var pt := Vector2(x + 0.25 + 0.5 * sx, y + 0.25 + 0.5 * sy)
						if Geometry2D.is_point_in_polygon(pt, inner):
							cov_in += 1
						if Geometry2D.is_point_in_polygon(pt, outer):
							cov_out += 1
				if cov_out > 0:
					var col := EDGE
					col.a = EDGE.a * float(cov_out) / 4.0
					if cov_in > 0:   # Gold ueber dem Rand (Anteil)
						col = col.lerp(GOLD, float(cov_in) / float(cov_out))
						col.a = maxf(col.a, float(cov_out) / 4.0)
					img.set_pixel(x, y, col)
		_tex = ImageTexture.create_from_image(img)
	return _tex
