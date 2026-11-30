class_name SimEntity
extends RefCounted
## Basis für Sim-Objekte (Gegner, Türme, Projektile). Keine Nodes (ADR-0005).

var id: int = 0
var alive := true

func kind() -> String:
	return "entity"

## Ein Tick Logik. Darf nur über `world` mit der Welt interagieren.
func step(_world: SimWorld) -> void:
	pass

## Alle zustandsrelevanten Werte als Integer (für StateHash/Resync).
func state_ints() -> Array[int]:
	return [id, 1 if alive else 0]
