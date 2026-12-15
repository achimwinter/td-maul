class_name ModeRegistry
extends RefCounted
## Alle verfuegbaren Spielmodi (ADR-0019). Maul zuerst (Standard), Rogue als zweiter Modus, Hero Line Wars (ADR-0026) zuletzt.

const DEFAULT_ID := "maul"
static var _modes: Dictionary = {}   ## id -> GameMode (Einfuegereihenfolge = Menue-Reihenfolge)

static func _ensure() -> void:
	if _modes.is_empty():
		for m in [MaulMode.new(), VersusMode.new(), RogueMode.new(), HeroMode.new()]:
			_modes[m.id] = m

static func ids() -> Array[String]:
	_ensure()
	var out: Array[String] = []
	for k in _modes:
		out.append(k)
	return out

static func has_mode(mode_id: String) -> bool:
	_ensure()
	return _modes.has(mode_id)

## Modus zur ID; null bei unbekannter ID (z.B. Handshake eines fremden Spiels).
static func get_mode(mode_id: String) -> GameMode:
	_ensure()
	return _modes.get(mode_id)

static func default_mode() -> GameMode:
	return get_mode(DEFAULT_ID)
