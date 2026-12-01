class_name RogueUpgradeCommand
extends Command
## Gold gegen Verbesserung eines Turms/Hilfsgebäudes: "power", "cooldown" oder "range".

var building_id: int = 0
var stat: String = "power"

func type_name() -> String:
	return "upgrade"

func apply(sim: SimBase) -> void:
	var world := sim as RogueSimWorld
	var b := world.get_entity(building_id) as RogueBuilding
	if b == null or not b.alive:
		return
	var price := world.upgrade_price(b)
	if world.gold < price:
		return
	if b.apply_upgrade(stat, world.rules["upgrades"]):  # Level erhöht sich nur bei Erfolg
		world.gold -= price

func _to_payload() -> Dictionary:
	return {"b": building_id, "st": stat}

func _valid_payload(d: Dictionary) -> bool:
	return Command.ok_int(d, "b") and Command.ok_str(d, "st")

func _from_payload(d: Dictionary) -> void:
	building_id = int(d["b"])
	stat = d["st"]

static func make(p_player: int, p_tick: int, p_seq: int, p_building: int, p_stat: String) -> RogueUpgradeCommand:
	var c := RogueUpgradeCommand.new()
	c.player_id = p_player
	c.tick = p_tick
	c.seq = p_seq
	c.building_id = p_building
	c.stat = p_stat
	return c
