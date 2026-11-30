class_name ChooseLevelUpCommand
extends Command
## Eine der 3 Level-up-Optionen wählen (index 0..2). Wirkt auf die älteste offene Wahl.

var index: int = 0

func type_name() -> String:
	return "choose_levelup"

func apply(world: SimWorld) -> void:
	world.choose_levelup(index)

func _to_payload() -> Dictionary:
	return {"ix": index}

func _from_payload(d: Dictionary) -> void:
	index = d["ix"]

static func make(p_player: int, p_tick: int, p_seq: int, p_index: int) -> ChooseLevelUpCommand:
	var c := ChooseLevelUpCommand.new()
	c.player_id = p_player
	c.tick = p_tick
	c.seq = p_seq
	c.index = p_index
	return c
