class_name UiPrefs
extends RefCounted
## Persistente Spieler-Einstellungen der UI in `user://ui_prefs.cfg` (im Web: IndexedDB): Sprache, Skalierung,
## Vollbild, zuletzt gewaehlter Modus. Modusspezifisches (Tutorial-Status) liegt je Modus getrennt in
## `user://<modus>/prefs.cfg` (ADR-0019). Enthaelt keine Sim-Daten.
## Audio-/Effekt-Einstellungen (Lautstaerke, reduce_effects, screen_shake) liegen im Autoload `Settings`.

const DEFAULTS := {
	"locale": "de",
	"ui_scale": 1.0,
	"fullscreen": false,
	"mode": "maul",   ## zuletzt gewaehlter Spielmodus
}
const MODE_DEFAULTS := {
	"tutorial_done": false,
	"solo_bots": 0,   ## Computergegner im Solo-Spiel (Modi mit Bots); 0 = Standard des Modus (`GameMode.solo_bots()`)
	"bot_level": "",   ## Bot-Stufe im Solo-Spiel ("" = Standard der Regeldaten)
	"faction": "",   ## zuletzt gewaehlte Fraktion ("" = Standard, erste Fraktion des Modus)
}
const LOCALES := ["de", "en"]
const SCALES := [1.0, 1.25, 1.5]

static var path := "user://ui_prefs.cfg"   ## Tests koennen den Pfad umlenken
static var mode_id := "maul"                          ## Modus, dessen Prefs gelten (`set_mode`)
static var mode_path_fmt := "user://%s/prefs.cfg"     ## Tests koennen den Pfad umlenken
static var _values: Dictionary = {}
static var _mode_values: Dictionary = {}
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
	if not _values["mode"] is String or not ModeRegistry.has_mode(_values["mode"]):
		_values["mode"] = ModeRegistry.DEFAULT_ID
	_loaded = true
	_load_mode(cf)

## Modus wechseln: dessen Prefs laden (eigener Speicherpfad je Modus).
static func set_mode(id: String) -> void:
	if not _loaded:
		load_prefs()
	mode_id = id
	_load_mode(null)

static func mode_path() -> String:
	return mode_path_fmt % mode_id

static func _load_mode(global_cf: ConfigFile) -> void:
	_mode_values = MODE_DEFAULTS.duplicate()
	var cf := ConfigFile.new()
	if cf.load(mode_path()) == OK:
		for k in MODE_DEFAULTS:
			if cf.has_section_key("mode", k) and typeof(cf.get_value("mode", k)) == typeof(MODE_DEFAULTS[k]):
				_mode_values[k] = cf.get_value("mode", k)
	elif mode_id == ModeRegistry.DEFAULT_ID and global_cf != null and global_cf.get_value("ui", "tutorial_done", false) == true:
		_mode_values["tutorial_done"] = true   # Altbestand: vor den Modi lag der Tutorial-Status in ui_prefs.cfg

static func save() -> void:
	var cf := ConfigFile.new()
	for k in _values:
		cf.set_value("ui", k, _values[k])
	cf.save(path)
	var mcf := ConfigFile.new()
	for k in _mode_values:
		mcf.set_value("mode", k, _mode_values[k])
	DirAccess.make_dir_recursive_absolute(mode_path().get_base_dir())
	mcf.save(mode_path())

static func get_value(key: String):
	if not _loaded:
		load_prefs()
	if MODE_DEFAULTS.has(key):
		return _mode_values.get(key, MODE_DEFAULTS[key])
	return _values.get(key, DEFAULTS.get(key))

## Setzt, speichert und wendet den Wert sofort an.
static func set_value(key: String, value) -> void:
	if not _loaded:
		load_prefs()
	if not DEFAULTS.has(key) and not MODE_DEFAULTS.has(key):
		return
	if key == "ui_scale":
		value = sanitize_scale(value)
	if MODE_DEFAULTS.has(key):
		_mode_values[key] = value
	else:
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
