class_name Art
extends RefCounted
## Zugriff auf den Sprite-Atlas (assets/sprites/world.png + world.json, erzeugt von tools/art).
## Regionsnamen siehe docs/ART.md. Nur Darstellung, kein Spielzustand.

const ATLAS_PATH := "res://assets/sprites/world.png"
const MANIFEST_PATH := "res://assets/sprites/world.json"

static var _atlas: Texture2D
static var _regions := {}          ## name -> Rect2
static var _decor: Array = []
static var _tex_cache := {}

static func _ensure() -> void:
	if _atlas != null:
		return
	_atlas = load(ATLAS_PATH)
	var f := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	for k in data["regions"]:
		var r: Array = data["regions"][k]
		_regions[k] = Rect2(r[0], r[1], r[2], r[3])
	_decor = data["decor"]

static func atlas() -> Texture2D:
	_ensure()
	return _atlas

static func has(name: String) -> bool:
	_ensure()
	return _regions.has(name)

static func region(name: String) -> Rect2:
	_ensure()
	assert(_regions.has(name), "Unbekannte Sprite-Region: " + name)
	return _regions[name]

## AtlasTexture (z.B. für Button-Icons), gecacht.
static func tex(name: String) -> AtlasTexture:
	if _tex_cache.has(name):
		return _tex_cache[name]
	var t := AtlasTexture.new()
	t.atlas = atlas()
	t.region = region(name)
	_tex_cache[name] = t
	return t

static func decor_names() -> Array:
	_ensure()
	return _decor

## Upgrade-Stufe (Anzahl Upgrades) -> Optik-Tier 0..3.
static func tier(level: int) -> int:
	if level <= 0:
		return 0
	if level <= 2:
		return 1
	if level <= 5:
		return 2
	return 3
