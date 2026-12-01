class_name UiPrefs
extends RefCounted
## Persistente Spieler-Einstellungen der UI (Sprache, Skalierung, Lautstaerke, Tutorial-Status)
## in `user://ui_prefs.cfg` (im Web: IndexedDB). Enthaelt keine Sim-Daten.
##
## Audio-/Effekt-Schluessel (volume_master/music/sfx, reduce_effects, screen_shake) heissen wie im
## technical-artist-Backend: existiert ein Autoload "Settings", bekommt es die Werte per
## `set_value(key, v)` bzw. als Property gespiegelt; sonst wirkt nur die Master-Lautstaerke direkt.

const DEFAULTS := {
	"locale": "de",
	"ui_scale": 1.0,
	"fullscreen": false,
	"volume_master": 0.8,
	"volume_music": 0.7,
	"volume_sfx": 0.8,
	"reduce_effects": false,
	"screen_shake": true,
	"tutorial_done": false,
}
const LOCALES := ["de", "en"]
const SCALES := [1.0, 1.25, 1.5]

static var path := "user://ui_prefs.cfg"   ## Tests koennen den Pfad umlenken
static var _values: Dictionary = {}
static var _loaded := false

static func load_prefs() -> void:
	_values = DEFAULTS.duplicate()
	var cf := ConfigFile.new()
	if cf.load(path) == OK:
		for k in DEFAULTS:
			if cf.has_section_key("ui", k):
				var v = cf.get_value("ui", k)
				if typeof(v) == typeof(DEFAULTS[k]) or (DEFAULTS[k] is float and v is int):
					_values[k] = v
	if not LOCALES.has(_values["locale"]):
		_values["locale"] = "de"
	_loaded = true

static func save() -> void:
	var cf := ConfigFile.new()
	for k in _values:
		cf.set_value("ui", k, _values[k])
	cf.save(path)

static func get_value(key: String):
	if not _loaded:
		load_prefs()
	return _values.get(key, DEFAULTS.get(key))

## Setzt, speichert und wendet den Wert sofort an.
static func set_value(key: String, value) -> void:
	if not _loaded:
		load_prefs()
	if not DEFAULTS.has(key):
		return
	_values[key] = value
	save()
	apply(key)

static func apply_all() -> void:
	for k in DEFAULTS:
		apply(k)

static func apply(key: String) -> void:
	var v = get_value(key)
	var loop := Engine.get_main_loop() as SceneTree
	match key:
		"locale":
			TranslationServer.set_locale(v)
		"ui_scale":
			if loop != null and loop.root != null:
				loop.root.content_scale_factor = v
		"fullscreen":
			if loop != null and loop.root != null and DisplayServer.get_name() != "headless":
				loop.root.mode = Window.MODE_FULLSCREEN if v else Window.MODE_WINDOWED
		"volume_master":
			AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(v), 0.0001)))
	_forward(loop, key, v)

## Spiegelt den Wert in ein vorhandenes Settings-Autoload (technical-artist), falls es existiert.
static func _forward(loop: SceneTree, key: String, v) -> void:
	var audio_key := key.begins_with("volume_") or key == "reduce_effects" or key == "screen_shake"
	if loop == null or loop.root == null or not audio_key:
		return
	var s := loop.root.get_node_or_null("Settings")
	if s == null:
		return
	if s.has_method("set_value"):
		s.call("set_value", key, v)
	elif key in s:
		s.set(key, v)

static func is_supported_locale(l: String) -> bool:
	return LOCALES.has(l)
