class_name CopyPasteSignaling
extends Signaling
## Signaling Stufe 1: Offer/Answer als kompakter Text-Code (Praefix "TDR1:", JSON -> Deflate ->
## Base64). Der Nutzer kopiert den Code (code_ready) und der Partner fuegt ihn ein (submit_code).

const PREFIX := "TDR1:"
static var _B64 := RegEx.create_from_string("^[A-Za-z0-9+/]+={0,2}$")

func is_manual() -> bool:
	return true

func send_signal(to_id: int, msg: Dictionary) -> void:
	code_ready.emit(to_id, encode(msg))

## Verarbeitet einen eingefuegten Code. Rueckgabe: "" bei Erfolg, sonst Fehlermeldung.
func submit_code(code: String) -> String:
	var msg := decode(code)
	if msg.is_empty():
		return tr("Ungueltiger oder beschaedigter Code.")
	signal_received.emit(msg["from"], msg)
	return ""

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
	if not (v["type"] in ["offer", "answer"]) or not (v["sdp"] is String):
		return {}
	v["from"] = int(v["from"])
	v["to"] = int(v["to"])
	if not (v.get("ice") is Array):
		v["ice"] = []
	return v
