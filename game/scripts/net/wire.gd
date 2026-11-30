class_name Wire
extends RefCounted
## Wire-Format: Nachrichten sind Dictionaries mit String-Schluessel "k" (Typ), kodiert mit
## var_to_bytes (ohne Objekte, daher sicher dekodierbar). Commands reisen als Command.to_dict().

static func encode(msg: Dictionary) -> PackedByteArray:
	return var_to_bytes(msg)

## Gibt ein leeres Dictionary zurueck, wenn die Daten ungueltig sind.
static func decode(data: PackedByteArray) -> Dictionary:
	if data.size() < 4:
		return {}
	var v = bytes_to_var(data)   # bewusst NICHT bytes_to_var_with_objects
	if v is Dictionary and v.get("k") is String:
		return v
	return {}

static func encode_commands(cmds: Array) -> Array:
	var out := []
	for c in cmds:
		out.append(c.to_dict())
	return out

## Dekodiert Commands defensiv (Netzdaten sind nicht vertrauenswuerdig). Setzt Spieler und Tick
## auf die vom Protokoll geprueften Werte. Ungueltige Eintraege werden verworfen.
## Erlaubte Command-Typen und ihre Payload-Schemata (Schluessel -> Variant.Type). Alles andere
## wird verworfen, damit _from_payload nie auf fehlenden/falsch typisierten Feldern laeuft.
const SCHEMA := {
	"buy": {"i": TYPE_STRING, "cx": TYPE_INT, "cy": TYPE_INT},
	"upgrade": {"b": TYPE_INT, "st": TYPE_STRING},
	"choose_levelup": {"ix": TYPE_INT},
}
const MAX_STRING := 64

static func valid_command(d: Variant) -> bool:
	if not (d is Dictionary and d.get("t") is String and d.get("s") is int):
		return false
	var schema: Dictionary = SCHEMA.get(d["t"], {})
	if schema.is_empty():
		return false
	for key in schema:
		if typeof(d.get(key)) != schema[key]:
			return false
		if schema[key] == TYPE_STRING and String(d[key]).length() > MAX_STRING:
			return false
	return true

## Dekodiert Commands defensiv (Netzdaten sind nicht vertrauenswuerdig). Setzt Spieler und Tick
## auf die vom Protokoll geprueften Werte. Ungueltige Eintraege werden verworfen; doppelte `seq`
## innerhalb des Frames ebenfalls (first-wins) - nie ein Fehlerfall.
static func decode_commands(arr: Variant, player_id: int, tick: int) -> Array[Command]:
	var out: Array[Command] = []
	if not arr is Array:
		return out
	CommandCatalog.register_all()
	var seen := {}
	for d in arr:
		if not valid_command(d) or seen.has(d["s"]) or not Command._registry.has(d["t"]):
			continue
		seen[d["s"]] = true
		var full: Dictionary = d.duplicate()
		full["p"] = player_id
		full["k"] = tick
		var c := Command.from_dict(full)
		if c != null:
			out.append(c)
	return out
