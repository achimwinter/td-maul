class_name Registry
extends RefCounted
## Lädt datengetriebene Inhalte aus res://data (ADR-0006). JSON-Zahlen werden zu int normalisiert.

static func load_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Datei nicht lesbar: %s" % path)
		return null
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed == null:
		push_error("Ungültiges JSON: %s" % path)
		return null
	var bad := find_non_int(parsed)
	if bad != "":
		push_error("%s: nicht-ganzzahliger Zahlenwert bei %s (Sim nutzt nur Integer, ADR-0008)" % [path, bad])
		return null
	return _normalize(parsed)

## Pfad (z.B. "wave.hp0[2]") des ersten nicht-ganzzahligen Zahlenwerts, sonst "".
static func find_non_int(v: Variant, path := "") -> String:
	if v is float:
		return "" if (is_finite(v) and v == floor(v) and absf(v) < 9.0e15) else (path if path != "" else "<Wurzel>")
	if v is Array:
		for i in v.size():
			var r := find_non_int(v[i], "%s[%d]" % [path, i])
			if r != "":
				return r
	elif v is Dictionary:
		for k in v:
			var r := find_non_int(v[k], "%s.%s" % [path, k] if path != "" else str(k))
			if r != "":
				return r
	return ""

## Alle Dateien eines Ordners als Dictionary id -> Daten.
static func load_dir(dir_path: String) -> Dictionary:
	var out := {}
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	var files := Array(dir.get_files())
	files.sort()
	for f in files:
		if f.ends_with(".json"):
			var d = load_json(dir_path.path_join(f))
			if d is Dictionary and d.has("id"):
				out[d["id"]] = d
	return out

static func _normalize(v: Variant) -> Variant:
	if v is float:
		return int(v) if v == floor(v) else v
	if v is Array:
		return v.map(func(x): return _normalize(x))
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _normalize(v[k])
		return d
	return v
