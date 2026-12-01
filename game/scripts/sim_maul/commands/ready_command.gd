class_name ReadyCommand
extends Command
## "Bereit" setzen oder zuruecknehmen. Die Bauphase endet vorzeitig, sobald alle Spieler der Liste
## (`SimWorld.roster`) bereit sind; sonst endet sie wie gewohnt per Timer. Wirkt nur in der Bauphase.

var value := true

func type_name() -> String:
	return "ready"

func apply(sim: SimBase) -> void:
	var world := sim as SimWorld
	world.try_ready(player_id, value)

func _to_payload() -> Dictionary:
	return {"v": 1 if value else 0}

func _valid_payload(d: Dictionary) -> bool:
	return Command.ok_int(d, "v", 0, 1)

func _from_payload(d: Dictionary) -> void:
	value = int(d["v"]) == 1

static func make(p_player: int, p_tick: int, p_seq: int, p_value: bool) -> ReadyCommand:
	var c := ReadyCommand.new()
	c.player_id = p_player
	c.tick = p_tick
	c.seq = p_seq
	c.value = p_value
	return c
