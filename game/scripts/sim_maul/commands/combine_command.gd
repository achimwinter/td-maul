class_name CombineCommand
extends Command
## Zwei eigene, behaltene Tuerme gleichen Typs und gleicher Stufe zu einem Turm der naechsten Stufe verschmelzen
## (ADR-0018). Der neue Turm steht auf `cell`, die Kachel `other` wird frei (Maze-Aenderung, nur Bauphase).

var cell: Vector2i = Vector2i.ZERO
var other: Vector2i = Vector2i.ZERO

func type_name() -> String:
	return "combine"

func field_cost() -> int:
	return 1

func apply(sim: SimBase) -> void:
	var world := sim as SimWorld
	world.try_combine(player_id, cell, other, true)

func _to_payload() -> Dictionary:
	return {"cx": cell.x, "cy": cell.y, "ox": other.x, "oy": other.y}

func _valid_payload(d: Dictionary) -> bool:
	for k in ["cx", "cy", "ox", "oy"]:
		if not Command.ok_int(d, k, -100000, 100000):
			return false
	return true

func _from_payload(d: Dictionary) -> void:
	cell = Vector2i(int(d["cx"]), int(d["cy"]))
	other = Vector2i(int(d["ox"]), int(d["oy"]))

static func make(p_player: int, p_tick: int, p_seq: int, p_cell: Vector2i, p_other: Vector2i) -> CombineCommand:
	var c := CombineCommand.new()
	c.player_id = p_player
	c.tick = p_tick
	c.seq = p_seq
	c.cell = p_cell
	c.other = p_other
	return c
