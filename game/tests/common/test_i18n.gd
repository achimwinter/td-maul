extends "res://tests/test_case.gd"
## Uebersetzungen: Vollstaendigkeit (jede tr()-Zeichenkette im Code und jeder Text in den Daten hat
## einen CSV-Schluessel mit de+en), gleiche Platzhalter, Laden im Projekt, Prefs-Persistenz.

const CSV := "res://locale/translations.csv"

func _rows() -> Dictionary:
	var f := FileAccess.open(CSV, FileAccess.READ)
	var rows := {}
	if f == null:
		failures.append("CSV fehlt")
		return rows
	f.get_csv_line()   # Kopfzeile
	while not f.eof_reached():
		var r := f.get_csv_line()
		if r.size() >= 3 and r[0] != "":
			rows[r[0]] = r
	return rows

func _gd_files(dir_path: String, out: Array[String]) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for n in d.get_directories():
		_gd_files(dir_path.path_join(n), out)
	for n in d.get_files():
		if n.ends_with(".gd"):
			out.append(dir_path.path_join(n))

func _placeholders(s: String) -> Array:
	var re := RegEx.create_from_string("%[-+0-9.]*[sdfx]|\\{v\\}")
	var l: Array = []
	for m in re.search_all(s):
		l.append(m.get_string())
	l.sort()
	return l

func test_csv_rows_complete() -> void:
	var rows := _rows()
	assert_true(rows.size() > 50, "zu wenige Zeilen")
	for k in rows:
		var r: PackedStringArray = rows[k]
		assert_true(r[1].strip_edges() != "", "de leer: %s" % k)
		assert_true(r[2].strip_edges() != "", "en leer: %s" % k)
		assert_eq(_placeholders(r[1]), _placeholders(r[2]), "Platzhalter de/en verschieden: %s" % k)

func test_code_strings_have_keys() -> void:
	var rows := _rows()
	var files: Array[String] = []
	_gd_files("res://scripts", files)
	var re := RegEx.create_from_string("\\btr_?\\(\"((?:[^\"\\\\]|\\\\.)*)\"\\)")
	for path in files:
		var text := FileAccess.get_file_as_string(path)
		for m in re.search_all(text):
			var key := m.get_string(1).replace("\\n", "\n").replace("\\\"", "\"")
			assert_true(rows.has(key), "%s: tr-Schluessel fehlt in CSV: %s" % [path.get_file(), key])

func test_no_orphan_csv_keys() -> void:
	## Jeder CSV-Schluessel muss als String-Literal im Code oder als Text in den Daten vorkommen (keine toten Rogue-Strings).
	var rows := _rows()
	var files: Array[String] = []
	_gd_files("res://scripts", files)
	var corpus := ""
	for path in files:
		corpus += FileAccess.get_file_as_string(path)
	var fs: Array[String] = []
	for m in ["maul", "rogue", "hero"]:
		fs.append("res://data/%s/rules.json" % m)
		for n in DirAccess.get_files_at("res://data/%s/shop" % m):
			if n.ends_with(".json"):
				fs.append("res://data/%s/shop/%s" % [m, n])
	for f in fs:
		corpus += FileAccess.get_file_as_string(f)
	for k in rows:
		var lit: String = "\"" + k.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n") + "\""
		assert_true(corpus.contains(lit), "toter Schluessel in translations.csv: %s" % k.left(60))

func _walk_texts(o, rows: Dictionary, src: String) -> void:
	if o is Dictionary:
		for k in o:
			if (k == "name" or k == "text") and o[k] is String:
				assert_true(rows.has(o[k]), "%s: Text fehlt in CSV: %s" % [src, o[k]])
			_walk_texts(o[k], rows, src)
	elif o is Array:
		for v in o:
			_walk_texts(v, rows, src)

func test_data_texts_have_keys() -> void:
	var rows := _rows()
	for m in ["maul", "rogue", "hero"]:
		_walk_texts(Registry.load_json("res://data/%s/rules.json" % m), rows, "rules")
		_walk_texts(Registry.load_dir("res://data/%s/shop" % m), rows, "shop")

func test_translations_loaded_in_project() -> void:
	var old := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	assert_eq(tr("Schließen"), "Close")
	TranslationServer.set_locale("de")
	assert_eq(tr("Schließen"), "Schließen")
	assert_eq(tr("Zurück zum Menü"), "Zurück zum Menü")
	TranslationServer.set_locale(old)

func test_prefs_roundtrip_and_validation() -> void:
	var old_path := UiPrefs.path
	var old_fmt := UiPrefs.mode_path_fmt
	var old_mode := UiPrefs.mode_id
	UiPrefs.path = "user://test_ui_prefs.cfg"
	UiPrefs.mode_path_fmt = "user://test_%s_prefs.cfg"
	UiPrefs.mode_id = "maul"
	DirAccess.remove_absolute(UiPrefs.path)
	DirAccess.remove_absolute(UiPrefs.mode_path())
	DirAccess.remove_absolute("user://test_rogue_prefs.cfg")
	UiPrefs.load_prefs()
	assert_eq(UiPrefs.get_value("locale"), "de")
	assert_eq(UiPrefs.get_value("tutorial_done"), false)
	UiPrefs._values["locale"] = "en"
	UiPrefs._values["ui_scale"] = 1.5
	UiPrefs._mode_values["tutorial_done"] = true
	UiPrefs.save()
	UiPrefs.load_prefs()
	assert_eq(UiPrefs.get_value("locale"), "en")
	assert_eq(UiPrefs.get_value("ui_scale"), 1.5)
	assert_eq(UiPrefs.get_value("tutorial_done"), true)
	# Tutorial-Status ist je Modus getrennt gespeichert
	UiPrefs.set_mode("rogue")
	assert_eq(UiPrefs.get_value("tutorial_done"), false, "Rogue hat eigenen Tutorial-Status")
	UiPrefs.set_value("tutorial_done", true)
	assert_true(FileAccess.file_exists("user://test_rogue_prefs.cfg"))
	UiPrefs.set_mode("maul")
	assert_eq(UiPrefs.get_value("tutorial_done"), true)
	assert_eq(UiPrefs.get_value("mode"), "maul")
	UiPrefs.set_value("mode", "rogue")
	UiPrefs.load_prefs()
	assert_eq(UiPrefs.get_value("mode"), "rogue")
	# kaputte/unbekannte Werte fallen auf Defaults zurueck
	var cf := ConfigFile.new()
	cf.set_value("ui", "locale", "xx")
	cf.set_value("ui", "ui_scale", "gross")
	cf.save(UiPrefs.path)
	UiPrefs.load_prefs()
	assert_eq(UiPrefs.get_value("locale"), "de")
	assert_eq(UiPrefs.get_value("ui_scale"), 1.0)
	DirAccess.remove_absolute(UiPrefs.path)
	DirAccess.remove_absolute("user://test_maul_prefs.cfg")
	DirAccess.remove_absolute("user://test_rogue_prefs.cfg")
	UiPrefs.path = old_path
	UiPrefs.mode_path_fmt = old_fmt
	UiPrefs.mode_id = old_mode
	UiPrefs.load_prefs()

func test_auto_scale_for_small_windows() -> void:
	assert_eq(UiPrefs.auto_scale(Vector2(1280, 720)), 1.0)
	assert_eq(UiPrefs.auto_scale(Vector2(1920, 1080)), 1.0)
	assert_true(UiPrefs.auto_scale(Vector2(800, 600)) > 1.2)
	assert_true(UiPrefs.auto_scale(Vector2(480, 800)) > 2.0)
	assert_true(UiPrefs.auto_scale(Vector2(100, 100)) <= 2.5)
	assert_eq(UiPrefs.auto_scale(Vector2.ZERO), 1.0)

func test_scale_sanitized() -> void:
	assert_eq(UiPrefs.sanitize_scale(0.0), 1.0)
	assert_eq(UiPrefs.sanitize_scale(50.0), 1.5)
	assert_eq(UiPrefs.sanitize_scale(-3), 1.0)
	assert_eq(UiPrefs.sanitize_scale("x"), 1.0)
	assert_eq(UiPrefs.sanitize_scale(NAN), 1.0)
	assert_eq(UiPrefs.sanitize_scale(1.25), 1.25)
	var old_path := UiPrefs.path
	UiPrefs.path = "user://test_ui_prefs2.cfg"
	var cf := ConfigFile.new()
	cf.set_value("ui", "ui_scale", 50.0)
	cf.save(UiPrefs.path)
	UiPrefs.load_prefs()
	assert_eq(UiPrefs.get_value("ui_scale"), 1.5)
	DirAccess.remove_absolute(UiPrefs.path)
	UiPrefs.path = old_path
	UiPrefs.load_prefs()
