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

## Look aus der Definition: `look_sprite`/`look_head`/`look_tint` (Fraktionsturm-Daten, Paket E), sonst die Tabellen
## je Turmtyp (neutrale Tuerme). `def` ist die Shop-Definition (Dictionary).
static func sprite_base(def: Dictionary) -> String:
	return def.get("look_art", def.get("look_sprite", BASE.get(type_of(def), "single")))

static func head_kind(def: Dictionary) -> String:
	return def.get("look_head", HEAD.get(type_of(def), "single"))

## Kopf-Sprite (Region head/<name>/<Stufe>) oder "" (kein Kopf). Eigene Sprites: `look_head_art`, sonst alte Koepfe single/area.
static func head_sprite(def: Dictionary) -> String:
	if def.has("look_head_art"):
		return def["look_head_art"]
	return head_kind(def)

## Kopfverhalten: "aim" (dreht zum Ziel), "orb" (schwebt, pulsiert), "none".
static func head_mode(def: Dictionary) -> String:
	if def.has("look_head_mode"):
		return def["look_head_mode"]
	return "aim" if head_kind(def) == "single" else "orb"

## Kopfhoehe: Pixel relativ zur Kachelmitte (negativ = nach oben); Daten `look_head_up` (positiv).
static func head_dy(def: Dictionary) -> float:
	return -float(def.get("look_head_up", 17 if head_mode(def) == "aim" else 21))

## Projektilsprite (fx/proj/<stil>) oder "" (alter Blitzstrahl); Treffer-Partikelart ("" = spark).
static func projectile(def: Dictionary) -> String:
	return def.get("look_proj", "")

static func hit_kind(def: Dictionary) -> String:
	return def.get("look_hit", "spark")

## Farbmodulation des Sprites: eigene (fertig gefaerbte) Sprites haben `look_mod` (weiss), sonst die Toenung.
static func body_mod(def: Dictionary) -> Color:
	var t = def.get("look_mod")
	if t is String and t.length() == 7:
		return Color.html(t)
	return tint(def)

static func tint(def: Dictionary) -> Color:
	var t = def.get("look_tint")
	if t is String and t.length() == 7:
		return Color.html(t)
	return TINT.get(type_of(def), Color.WHITE)

## Stufe (1..3): Toenung wird heller/saettigter, Groesse waechst (nur Anzeige, ohne neue Assets).
static func tier_tint(def: Dictionary, tier: int) -> Color:
	var c := body_mod(def)
	return c.lerp(Color(1.25, 1.2, 1.0), 0.0 if tier <= 1 else (0.12 if tier == 2 else (0.25 if tier == 3 else (0.32 if tier == 4 else 0.4))))

static func tier_scale(tier: int) -> float:
	return 1.0 if tier <= 1 else (1.08 if tier == 2 else (1.18 if tier == 3 else (1.22 if tier == 4 else 1.26)))

static func type_of(def: Dictionary) -> String:
	return def.get("type", def.get("id", ""))

static func tier_index(tier: int) -> int:
	return clampi(tier - 1, 0, 2)   # Sprite-Varianten 0..2; Stufe 4/5 (ADR-0023) nutzen die Stufe-3-Optik

## Icon fuer Buttons (Stein: gezeichnet, sonst Atlas-Sprite).
static func icon(def: Dictionary) -> Texture2D:
	if type_of(def) == "stone":
		return stone_icon()
	return Art.tex("building/%s/%d" % [sprite_base(def), tier_index(int(def.get("tier", 1)))])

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
