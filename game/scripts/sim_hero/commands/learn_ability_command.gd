class_name LearnAbilityCommand
extends Command
## Einen Fertigkeitspunkt in Faehigkeit `index` (0-2, 3 = Ultimate) stecken (naechster Rang, wenn das Level reicht).

var index := 0

func type_name() -> String:
	return "hero_learn"

func apply(sim: SimBase) -> void:
	(sim as HeroWorld).try_learn(player_id, index)

func _to_payload() -> Dictionary:
	return {"i": index}

func _valid_payload(d: Dictionary) -> bool:
	return Command.ok_int(d, "i", 0, 3)

func _from_payload(d: Dictionary) -> void:
	index = int(d["i"])

static func make(p_player: int, p_tick: int, p_seq: int, p_index: int) -> LearnAbilityCommand:
	var c := LearnAbilityCommand.new()
	c.player_id = p_player
	c.tick = p_tick
	c.seq = p_seq
	c.index = p_index
	return c
