class_name CopyPasteSignaling
extends Signaling
## Signaling Stufe 1: Offer/Answer als kompakter Text-Code (Praefix "TDR1:", JSON -> Deflate ->
## Base64). Der Nutzer kopiert den Code (code_ready) und der Partner fuegt ihn ein (submit_code).

const PREFIX := "TDR1:"
const MAX_CODE_LENGTH := 65536
const MAX_ICE := 32
var mode_id := ""    ## Spielmodus dieser Sitzung (ADR-0019): steckt im Code, fremde Modi werden freundlich abgelehnt
static var _B64 := RegEx.create_from_string("^[A-Za-z0-9+/]+={0,2}$")

func is_manual() -> bool:
	return true

func send_signal(to_id: int, msg: Dictionary) -> void:
	var m := msg.duplicate()
	if mode_id != "":
		m["mode"] = mode_id
	code_ready.emit(to_id, encode(m))

## Verarbeitet einen eingefuegten Code. Rueckgabe: "" bei Erfolg, sonst Fehlermeldung.
func submit_code(code: String) -> String:
	var msg := decode(code)
	if msg.is_empty():
		return tr("Ungueltiger oder beschaedigter Code.")
	if mode_id != "" and msg.get("mode", "") != "" and msg["mode"] != mode_id:
		return tr("Dieser Code gehört zu einem anderen Spielmodus (%s). Wähle im Menü denselben Modus wie dein Partner.") % _mode_label(msg["mode"])
	signal_received.emit(msg["from"], msg)
	return ""

## Anzeigename eines Modus aus dem Code (nur bekannte Namen; sonst die gekuerzte ID).
func _mode_label(mid: String) -> String:
	var m := ModeRegistry.get_mode(mid)
	return tr(m.title_key) if m != null else mid.left(16)

static func encode(msg: Dictionary) -> String:
	var raw := JSON.stringify(msg).to_utf8_buffer()
	var packed := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	# Originalgroesse mitgeben (decompress braucht sie)
	var head := PackedByteArray()
	head.resize(4)
	head.encode_u32(0, raw.size())
	head.append_array(packed)
	return PREFIX + Marshalls.raw_to_base64(head)

## Leeres Dictionary bei ungueltigem Code.
static func decode(code: String) -> Dictionary:
	if code.length() > MAX_CODE_LENGTH:
		return {}
	var s := code.strip_edges().replace("\n", "").replace("\r", "").replace(" ", "")
	if not s.begins_with(PREFIX):
		return {}
	var body := s.substr(PREFIX.length())
	if body.length() % 4 != 0 or not _B64.search(body):
		return {}
	var head := Marshalls.base64_to_raw(body)
	if head.size() < 5:
		return {}
	var size := head.decode_u32(0)
	if size == 0 or size > 200000:
		return {}
	var raw := head.slice(4).decompress(size, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != size:
		return {}
	var v = JSON.parse_string(raw.get_string_from_utf8())
	if not (v is Dictionary):
		return {}
	for key in ["from", "to", "type", "sdp"]:
		if not v.has(key):
			return {}
	if not (v["type"] is String and v["type"] in ["offer", "answer"]) or not (v["sdp"] is String):
		return {}
	if not ((v["from"] is float or v["from"] is int) and (v["to"] is float or v["to"] is int)):
		return {}
	v["from"] = int(v["from"])
	v["to"] = int(v["to"])
	var ice: Array = []
	if v.get("ice") is Array:
		for c in v["ice"]:
			if ice.size() >= MAX_ICE:
				break
			if c is Array and c.size() == 3 and c[0] is String and (c[1] is float or c[1] is int) and c[2] is String:
				ice.append([c[0], int(c[1]), c[2]])
	v["ice"] = ice
	if v.get("mode") is String and v["mode"].length() <= 32:
		pass   # Modus-ID bleibt erhalten (submit_code prueft sie)
	else:
		v.erase("mode")
	return v
