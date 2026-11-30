class_name Command
extends RefCounted
## Basisklasse für Spieleraktionen (ADR-0004). Commands sind serialisierbar und werden
## zu einem festen Tick auf allen Peers in identischer Reihenfolge ausgeführt.
## Subklassen überschreiben type_name(), apply(), _to_payload(), _from_payload().

var player_id: int = 0
var tick: int = 0     ## Tick, zu dem der Command ausgeführt wird
var seq: int = 0      ## Reihenfolge pro Spieler und Tick (Tie-Breaker)

static var _registry: Dictionary = {}  # type_name -> GDScript

static func register(script: GDScript) -> void:
	_registry[script.new().type_name()] = script

func type_name() -> String:
	return "base"

## Wirkung auf die Welt. Muss deterministisch sein.
func apply(_world: SimWorld) -> void:
	pass

func to_dict() -> Dictionary:
	var d := {"t": type_name(), "p": player_id, "k": tick, "s": seq}
	d.merge(_to_payload())
	return d

static func from_dict(d: Dictionary) -> Command:
	var script: GDScript = _registry.get(d["t"])
	if script == null:
		push_error("Unbekannter Command-Typ: %s" % d["t"])
		return null
	var c: Command = script.new()
	c.player_id = d["p"]
	c.tick = d["k"]
	c.seq = d["s"]
	c._from_payload(d)
	return c

func _to_payload() -> Dictionary:
	return {}

func _from_payload(_d: Dictionary) -> void:
	pass
