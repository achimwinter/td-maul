class_name UiPrefs
extends RefCounted
## Persistente Spieler-Einstellungen der UI (Sprache, Skalierung, Vollbild, Tutorial-Status)
## in `user://ui_prefs.cfg` (im Web: IndexedDB). Enthaelt keine Sim-Daten.
## Audio-/Effekt-Einstellungen (Lautstaerke, reduce_effects, screen_shake) liegen im Autoload `Settings`.

const DEFAULTS := {
	"locale": "de",
	"ui_scale": 1.0,
	"fullscreen": false,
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
	_values["ui_scale"] = sanitize_scale(_values["ui_scale"])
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
	if key == "ui_scale":
		value = sanitize_scale(value)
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
			refresh_scale()
		"fullscreen":
			if loop != null and loop.root != null and DisplayServer.get_name() != "headless":
				loop.root.mode = Window.MODE_FULLSCREEN if v else Window.MODE_WINDOWED

static func is_supported_locale(l: String) -> bool:
	return LOCALES.has(l)

## Zusatzfaktor fuer kleine Fenster (Handy/Hochformat): hohes Ziel = Bedienelemente bleiben >= ca. 44 px gross.
## `win` = Fenstergroesse in Pixeln; Basisgroesse 1280x720 (project.godot, canvas_items/expand).
static func auto_scale(win: Vector2) -> float:
	if win.x <= 0.0 or win.y <= 0.0:
		return 1.0
	var s := minf(win.x / 1280.0, win.y / 720.0)
	return clampf(0.8 / s, 1.0, 2.5)

static func refresh_scale() -> void:
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null or loop.root == null:
		return
	var f := float(get_value("ui_scale")) * auto_scale(Vector2(loop.root.size))
	if not is_equal_approx(loop.root.content_scale_factor, f):
		loop.root.content_scale_factor = f

## Erlaubt nur die angebotenen Stufen (SCALES); alles andere (0, NaN, 50 ...) -> naechste gueltige bzw. 1.0.
static func sanitize_scale(v) -> float:
	if not (v is float or v is int) or is_nan(float(v)) or is_inf(float(v)):
		return 1.0
	var best := 1.0
	var best_d := INF
	for s in SCALES:
		var d := absf(float(s) - float(v))
		if d < best_d:
			best_d = d
			best = s
	return best
