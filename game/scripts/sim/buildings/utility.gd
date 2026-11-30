class_name Utility
extends Building
## Hilfsgebäude: erzeugt nach jedem Cooldown Gold oder EXP.

var produces: String
var amount: int

func _init(def: Dictionary = {}, p_cell := Vector2i.ZERO, p_owner := 0) -> void:
	if def.is_empty():
		return
	_setup_base(def, p_cell, p_owner)
	produces = def["produces"]
	amount = def["amount"]
	_cd_left = cooldown

func kind() -> String:
	return "utility"

func step(world: SimWorld) -> void:
	if not _tick_cooldown():
		return
	if produces == "gold":
		world.gold += amount
	else:
		world.exp += amount
	_cd_left = cooldown

func state_ints() -> Array[int]:
	return super.state_ints() + [amount]
