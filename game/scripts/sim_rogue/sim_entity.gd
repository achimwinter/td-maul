class_name RogueSimEntity
extends RefCounted
## Basis für Sim-Objekte (Gegner, Türme, Projektile). Keine Nodes (ADR-0005).

var id: int = 0
var alive := true

func kind() -> String:
	return "entity"

## Ein Tick Logik. Darf nur über `world` mit der Welt interagieren.
func step(_world: RogueSimWorld) -> void:
	pass

## Alle zustandsrelevanten Werte als Integer (für StateHash/Resync).
func state_ints() -> Array[int]:
	return [id, 1 if alive else 0]

## Identitaetsdaten (Typ/Definition/Besitzer), fliessen in den State-Hash (ADR-0014).
func identity_strings() -> Array[String]:
	return [kind()]

## Snapshot (Resync, ADR-0014): nur Integer/Strings/Arrays/Dictionaries.
func to_dict() -> Dictionary:
	return {"kind": kind(), "id": id, "alive": alive}

func load_dict(d: Dictionary) -> void:
	id = d["id"]
	alive = d["alive"]
