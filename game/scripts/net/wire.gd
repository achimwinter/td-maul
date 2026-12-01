class_name Wire
extends RefCounted
## Wire-Format: Nachrichten sind Dictionaries mit String-Schluessel "k" (Typ), kodiert mit
## var_to_bytes (ohne Objekte, daher sicher dekodierbar). Commands reisen als Command.to_dict().

## Obergrenze Commands je Spieler und Tick: Sender (LockstepSession._publish) und Empfaenger (_on_input)
## nutzen dieselbe Konstante, ueberzaehlige Commands werden auf spaetere Ticks verschoben.
const MAX_CMDS_PER_FRAME := 32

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

## Einzige Quelle fuer erlaubte Command-Typen und Nutzlast-Pruefung ist die Command-Klasse selbst
## (`CommandCatalog` + `Command._valid_payload`, via `Command.from_dict`). Kein zweites Schema hier.
static func valid_command(d: Variant) -> bool:
	CommandCatalog.register_all()
	return d is Dictionary and d.get("t") is String and Command._registry.has(d["t"]) \
		and d.get("s") is int and d["s"] >= 0   ## seq >= 0 (Netzpfad)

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
		if not valid_command(d) or seen.has(d["s"]):
			continue
		seen[d["s"]] = true
		var full: Dictionary = d.duplicate()
		full["p"] = player_id
		full["k"] = tick
		var c := Command.from_dict(full)
		if c != null:
			out.append(c)
	return out
