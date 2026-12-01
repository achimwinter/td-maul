extends Node
## Autoload `Settings`: Nutzereinstellungen, persistiert in user://settings.cfg (im Web: IndexedDB).
## Schlüssel: volume_master / volume_music / volume_sfx (0..1), mute, reduce_effects, screen_shake.
## UI dafür baut der ui-engineer; Audio/View lesen nur über get_value() und das Signal `changed`.
## Kein class_name (Autoload-Name genügt); Tests instanziieren das Skript mit eigenem `path`.

signal changed(key: String)

const DEFAULT_PATH := "user://settings.cfg"
const SECTION := "settings"
const DEFAULTS := {
	"volume_master": 0.8,
	"volume_music": 0.5,
	"volume_sfx": 0.8,
	"mute": false,
	"reduce_effects": false,   ## weniger Partikel, keine Popups/Ringe/Shake (Barrierefreiheit, Performance)
	"screen_shake": true,
}

var path := DEFAULT_PATH
var values: Dictionary = DEFAULTS.duplicate()

func _ready() -> void:
	load_file()

func get_value(key: String):
	return values.get(key, DEFAULTS.get(key))

## Setzt und speichert; Lautstärken werden auf 0..1 begrenzt. Unbekannte Schlüssel/Typen werden ignoriert.
func set_value(key: String, v, save := true) -> void:
	if not DEFAULTS.has(key):
		return
	var coerced = _coerce(key, v)
	if coerced == null:
		return
	if values[key] == coerced:
		return
	values[key] = coerced
	if save:
		save_file()
	changed.emit(key)

func _coerce(key: String, v):
	var d = DEFAULTS[key]
	if d is bool:
		return bool(v) if (v is bool or v is int) else null
	if d is float:
		return clampf(float(v), 0.0, 1.0) if (v is float or v is int) else null
	return null

func load_file() -> void:
	values = DEFAULTS.duplicate()
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return
	for key in DEFAULTS:
		if cf.has_section_key(SECTION, key):
			var c = _coerce(key, cf.get_value(SECTION, key))
			if c != null:
				values[key] = c

func save_file() -> void:
	var cf := ConfigFile.new()
	for key in values:
		cf.set_value(SECTION, key, values[key])
	cf.save(path)
