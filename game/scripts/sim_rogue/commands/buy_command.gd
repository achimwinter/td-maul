class_name RogueBuyCommand
extends Command
## Gebäude aus dem Shop kaufen und auf eine freie Kachel setzen.

var item_id: String = ""
var cell: Vector2i = Vector2i.ZERO

func type_name() -> String:
	return "buy"

func apply(sim: SimBase) -> void:
	var world := sim as RogueSimWorld
	var def: Dictionary = world.shop_defs.get(item_id, {})
	if def.is_empty() or not world.can_build_at(cell):
		return
	var price := world.price_of(item_id)
	if world.gold < price:
		return
	world.gold -= price
	world.record_purchase(item_id)
	world.place_building(def, cell, player_id)

func _to_payload() -> Dictionary:
	return {"i": item_id, "cx": cell.x, "cy": cell.y}

func _valid_payload(d: Dictionary) -> bool:
	return Command.ok_str(d, "i") and Command.ok_int(d, "cx", -100000, 100000) and Command.ok_int(d, "cy", -100000, 100000)

func _from_payload(d: Dictionary) -> void:
	item_id = d["i"]
	cell = Vector2i(int(d["cx"]), int(d["cy"]))

static func make(p_player: int, p_tick: int, p_seq: int, p_item: String, p_cell: Vector2i) -> RogueBuyCommand:
	var c := RogueBuyCommand.new()
	c.player_id = p_player
	c.tick = p_tick
	c.seq = p_seq
	c.item_id = p_item
	c.cell = p_cell
	return c
