class_name BuyUnitCommand
extends Command
## `count` Einheiten vom Typ `unit` kaufen und auf die Lane des Spielers `target` senden (ein Spieler eines anderen, lebenden Teams).
## Erhoeht das Einkommen des Absenders dauerhaft.

var unit := ""
var count := 1
var target := 0

func type_name() -> String:
	return "hero_buy_unit"

func apply(sim: SimBase) -> void:
	(sim as HeroWorld).try_send(player_id, unit, count, target)

func _to_payload() -> Dictionary:
	return {"u": unit, "n": count, "to": target}

func _valid_payload(d: Dictionary) -> bool:
	return Command.ok_str(d, "u") and Command.ok_int(d, "n", 1, 1000) and Command.ok_int(d, "to", 0, 63)

func _from_payload(d: Dictionary) -> void:
	unit = d["u"]
	count = int(d["n"])
	target = int(d["to"])

static func make(p_player: int, p_tick: int, p_seq: int, p_unit: String, p_count: int, p_target: int) -> BuyUnitCommand:
	var c := BuyUnitCommand.new()
	c.player_id = p_player
	c.tick = p_tick
	c.seq = p_seq
	c.unit = p_unit
	c.count = p_count
	c.target = p_target
	return c
