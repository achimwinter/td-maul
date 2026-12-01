class_name SellCommand
extends Command
## Eigenen Turm verkaufen (Teilerstattung rules.sell_permille des bezahlten Preises).

var cell: Vector2i = Vector2i.ZERO

func type_name() -> String:
	return "sell"

func field_cost() -> int:
	return 1

func apply(sim: SimBase) -> void:
	var world := sim as SimWorld
	world.try_sell(player_id, cell, true)

func _to_payload() -> Dictionary:
	return {"cx": cell.x, "cy": cell.y}

func _valid_payload(d: Dictionary) -> bool:
	return Command.ok_int(d, "cx", -100000, 100000) and Command.ok_int(d, "cy", -100000, 100000)

func _from_payload(d: Dictionary) -> void:
	cell = Vector2i(int(d["cx"]), int(d["cy"]))

static func make(p_player: int, p_tick: int, p_seq: int, p_cell: Vector2i) -> SellCommand:
	var c := SellCommand.new()
	c.player_id = p_player
	c.tick = p_tick
	c.seq = p_seq
	c.cell = p_cell
	return c
