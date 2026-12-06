class_name RelicCommand
extends Command
## Relikt aus dem offenen Angebot waehlen (Index). Jeder Spieler des Rosters darf; der erste Command gewinnt.

var index := 0

func type_name() -> String:
	return "relic"

func apply(sim: SimBase) -> void:
	(sim as SimWorld).try_pick_relic(player_id, index)

func _to_payload() -> Dictionary:
	return {"i": index}

func _valid_payload(d: Dictionary) -> bool:
	return Command.ok_int(d, "i", 0, 15)

func _from_payload(d: Dictionary) -> void:
	index = int(d["i"])

static func make(p_player: int, p_tick: int, p_seq: int, p_index: int) -> RelicCommand:
	var c := RelicCommand.new()
	c.player_id = p_player
	c.tick = p_tick
	c.seq = p_seq
	c.index = p_index
	return c
