class_name MoveHeroCommand
extends Command
## Held zu einem Punkt der eigenen Zone laufen lassen (Zentikacheln, Weltkoordinaten). Ausserhalb der Zone wird geklemmt.

var x := 0
var y := 0

func type_name() -> String:
	return "hero_move"

func apply(sim: SimBase) -> void:
	(sim as HeroWorld).try_move(player_id, x, y)

func _to_payload() -> Dictionary:
	return {"x": x, "y": y}

func _valid_payload(d: Dictionary) -> bool:
	return Command.ok_int(d, "x", -1000000, 1000000) and Command.ok_int(d, "y", -1000000, 1000000)

func _from_payload(d: Dictionary) -> void:
	x = int(d["x"])
	y = int(d["y"])

static func make(p_player: int, p_tick: int, p_seq: int, p_x: int, p_y: int) -> MoveHeroCommand:
	var c := MoveHeroCommand.new()
	c.player_id = p_player
	c.tick = p_tick
	c.seq = p_seq
	c.x = p_x
	c.y = p_y
	return c
