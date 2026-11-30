class_name BuildInfo
extends RefCounted
## Build-Kennung fuer den Koop-Handshake: Projektversion plus optional `res://build_id.txt`
## (vom Export/CI mit dem Git-Hash geschrieben). Ohne Datei: nur die Version (Dev-Builds).
## Unterschiedliche Builds koennen verschieden simulieren und werden beim Beitritt abgelehnt.

static var _cached := ""

static func id() -> String:
	if _cached != "":
		return _cached
	var v := str(ProjectSettings.get_setting("application/config/version", "dev"))
	var f := FileAccess.open("res://build_id.txt", FileAccess.READ)
	if f != null:
		v += "+" + f.get_as_text().strip_edges().left(16)
	_cached = v
	return v
