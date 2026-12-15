class_name CastAbilityCommand
extends Command
## Faehigkeit `index` (0-2, 3 = Ultimate) des eigenen Helden wirken; (x, y) = Zielpunkt (nur bei Zielgebiets-Faehigkeiten gelesen).

var index := 0
var x := 0
var y := 0

func type_name() -> String:
	return "hero_cast"

func apply(sim: SimBase) -> void:
	(sim as HeroWorld).try_cast(player_id, index, x, y)

func _to_payload() -> Dictionary:
	return {"i": index, "x": x, "y": y}

func _valid_payload(d: Dictionary) -> bool:
	return Command.ok_int(d, "i", 0, 3) and Command.ok_int(d, "x", -1000000, 1000000) and Command.ok_int(d, "y", -1000000, 1000000)

func _from_payload(d: Dictionary) -> void:
	index = int(d["i"])
	x = int(d["x"])
	y = int(d["y"])

static func make(p_player: int, p_tick: int, p_seq: int, p_index: int, p_x := 0, p_y := 0) -> CastAbilityCommand:
	var c := CastAbilityCommand.new()
	c.player_id = p_player
	c.tick = p_tick
	c.seq = p_seq
	c.index = p_index
	c.x = p_x
	c.y = p_y
	return c
