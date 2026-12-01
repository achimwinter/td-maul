class_name TowerLook
extends RefCounted
## Darstellung der Turmtypen (nur Anzeige): welcher Atlas-Sprite, welche Toenung, welcher Kopf. Neue Typen aus den Daten
## ohne eigenes Sprite bekommen ein vorhandenes Sprite plus Toenung. Die Stufe waehlt die Sprite-Variante 0..3.

const BASE := {"single": "single", "area": "area", "slow": "area", "poison": "single"}
const HEAD := {"single": "single", "area": "area", "slow": "area", "poison": "single"}
const TINT := {
	"single": Color(1, 1, 1), "area": Color(1, 1, 1), "slow": Color(0.6, 0.85, 1.3), "poison": Color(0.65, 1.2, 0.55),
}
const STONE_COLOR := Color(0.55, 0.56, 0.6)

static var _stone_icon: ImageTexture

static func sprite_base(type_id: String) -> String:
	return BASE.get(type_id, "single")

static func head_kind(type_id: String) -> String:
	return HEAD.get(type_id, "single")

static func tint(type_id: String) -> Color:
	return TINT.get(type_id, Color.WHITE)

static func tier_index(tier: int) -> int:
	return clampi(tier - 1, 0, 3)

## Icon fuer Buttons (Stein: gezeichnet, sonst Atlas-Sprite).
static func icon(def: Dictionary) -> Texture2D:
	var type_id: String = def.get("type", def.get("id", ""))
	if type_id == "stone":
		return stone_icon()
	return Art.tex("building/%s/%d" % [sprite_base(type_id), tier_index(int(def.get("tier", 1)))])

static func stone_icon() -> Texture2D:
	if _stone_icon == null:
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		for y in 32:
			for x in 32:
				var dx := (x - 16.0) / 13.0
				var dy := (y - 18.0) / 10.0
				if dx * dx + dy * dy <= 1.0:
					var shade := 1.0 - 0.35 * clampf((dy + 1.0) * 0.5, 0.0, 1.0) + 0.12 * clampf(-dx - dy, 0.0, 1.0)
					img.set_pixel(x, y, Color(STONE_COLOR.r * shade, STONE_COLOR.g * shade, STONE_COLOR.b * shade))
		_stone_icon = ImageTexture.create_from_image(img)
	return _stone_icon

## Umriss eines Steins um den Mittelpunkt `c` (kleines unregelmaessiges Vieleck), in Pixeln.
static func stone_polygon(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var k := [1.0, 0.82, 0.95, 0.78, 1.0, 0.86, 0.92, 0.8]
	for i in 8:
		var a := TAU * float(i) / 8.0 + 0.2
		pts.append(c + Vector2(cos(a) * r * k[i], sin(a) * r * k[i] * 0.8))
	return pts
