class_name PlaceTowerCommand
extends Command

var tower_id: String = ""
var cell: Vector2i = Vector2i.ZERO

func type_name() -> String:
	return "place_tower"

func apply(world: SimWorld) -> void:
	var def: Dictionary = world.tower_defs.get(tower_id, {})
	if def.is_empty():
		return
	if not world.map.is_buildable(cell) or world.tower_at(cell) != null:
		return
	if world.gold < def["cost"]:
		return
	world.gold -= def["cost"]
	world.add_entity(Tower.new(def, cell, player_id))

func _to_payload() -> Dictionary:
	return {"tw": tower_id, "cx": cell.x, "cy": cell.y}

func _from_payload(d: Dictionary) -> void:
	tower_id = d["tw"]
	cell = Vector2i(d["cx"], d["cy"])

static func make(p_player: int, p_tick: int, p_seq: int, p_tower: String, p_cell: Vector2i) -> PlaceTowerCommand:
	var c := PlaceTowerCommand.new()
	c.player_id = p_player
	c.tick = p_tick
	c.seq = p_seq
	c.tower_id = p_tower
	c.cell = p_cell
	return c
