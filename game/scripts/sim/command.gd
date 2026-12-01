class_name Command
extends RefCounted
## Basisklasse für Spieleraktionen (ADR-0004). Commands sind serialisierbar und werden
## zu einem festen Tick auf allen Peers in identischer Reihenfolge ausgeführt.
## Subklassen überschreiben type_name(), apply(), _to_payload(), _from_payload().

var player_id: int = 0
var tick: int = 0     ## Tick, zu dem der Command ausgeführt wird
var seq: int = 0      ## Reihenfolge pro Spieler und Tick (Tie-Breaker)

## Wegrechnende Commands je Spieler und Tick, die die Sim hoechstens ausfuehrt (Missbrauchsschutz, #4).
## Ehrliche Sender (Solo-/Lockstep-Quelle) verteilen ihre Commands darueber hinaus selbst auf mehrere Ticks.
const MAX_HEAVY_PER_TICK := 2

static var _registry: Dictionary = {}  # type_name -> GDScript

## Registry leeren (Moduswechsel, ADR-0019): danach nur Typen des aktiven Modus.
static func reset_registry() -> void:
	_registry.clear()

static func register(script: GDScript) -> void:
	_registry[script.new().type_name()] = script

func type_name() -> String:
	return "base"

## 1 = rechnet Wege neu (zaehlt zum Tick-Budget), sonst 0.
func field_cost() -> int:
	return 0

## Wirkung auf die Welt. Muss deterministisch sein.
func apply(_world: SimBase) -> void:
	pass

func to_dict() -> Dictionary:
	var d := {"t": type_name(), "p": player_id, "k": tick, "s": seq}
	d.merge(_to_payload())
	return d

## Obergrenze für Beträge in Netz-Commands (Schutz vor absurden Werten, nicht Spielregel).
const MAX_ABS := 1 << 31
const MAX_STR := 64

## Ganzzahl (auch als JSON-Zahl/float mit ganzzahligem Wert) im Bereich [lo, hi]?
static func ok_int(d: Dictionary, key: String, lo := -MAX_ABS, hi := MAX_ABS) -> bool:
	var v = d.get(key)
	if v is int:
		return v >= lo and v <= hi
	if v is float:
		return is_finite(v) and v == floorf(v) and absf(v) <= float(MAX_ABS) and v >= lo and v <= hi
	return false

static func ok_str(d: Dictionary, key: String) -> bool:
	var v = d.get(key)
	return v is String and v.length() <= MAX_STR

## Deserialisiert einen Command. Gibt bei fehlenden Schlüsseln, falschen Typen oder unbekanntem Typ `null`
## zurück (kein Absturz, nur Warnung) - Aufrufer müssen null verwerfen.
static func from_dict(d: Dictionary) -> Command:
	var t = d.get("t")
	if not t is String:
		push_warning("Command ohne Typ verworfen")
		return null
	var script: GDScript = _registry.get(t)
	if script == null:
		push_warning("Unbekannter Command-Typ: %s" % str(t).left(MAX_STR))
		return null
	for key in ["p", "k", "s"]:
		if not ok_int(d, key):
			push_warning("Command %s: Feld %s fehlt/ungültig" % [t, key])
			return null
	var c: Command = script.new()
	if not c._valid_payload(d):
		push_warning("Command %s: ungültige Nutzdaten" % t)
		return null
	c.player_id = int(d["p"])
	c.tick = int(d["k"])
	c.seq = int(d["s"])
	c._from_payload(d)
	return c

## Subklassen prüfen ihre Nutzdaten (Schlüssel/Typen), bevor `_from_payload` sie liest.
func _valid_payload(_d: Dictionary) -> bool:
	return true

func _to_payload() -> Dictionary:
	return {}

func _from_payload(_d: Dictionary) -> void:
	pass
