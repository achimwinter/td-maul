class_name Tower
extends SimEntity
## Turm: sucht den am weitesten fortgeschrittenen Gegner in Reichweite ("first"), feuert Projektile.

var def_id: String
var cell: Vector2i
var owner_id: int
var x: int
var y: int
var range_fx: int
var damage: int
var cooldown: int
var projectile_speed: int
var _cd_left := 0

func _init(def: Dictionary = {}, p_cell := Vector2i.ZERO, p_owner := 0) -> void:
	if def.is_empty():
		return
	def_id = def["id"]
	cell = p_cell
	owner_id = p_owner
	var c := MapDef.cell_center(cell)
	x = c.x
	y = c.y
	range_fx = def["range"]
	damage = def["damage"]
	cooldown = def["cooldown"]
	projectile_speed = def["projectile_speed"]

func kind() -> String:
	return "tower"

func step(world: SimWorld) -> void:
	if _cd_left > 0:
		_cd_left -= 1
		return
	var target := _find_target(world)
	if target == null:
		return
	world.add_entity(Projectile.new(x, y, target.id, damage, projectile_speed))
	_cd_left = cooldown

func _find_target(world: SimWorld) -> Enemy:
	var best: Enemy = null
	var best_prog := -1
	var r2 := range_fx * range_fx
	for e in world.entities:  # Reihenfolge = id aufsteigend => Gleichstand gewinnt kleinste id
		if e is Enemy and e.alive:
			var dx: int = e.x - x
			var dy: int = e.y - y
			if dx * dx + dy * dy <= r2:
				var p: int = e.progress(world)
				if p > best_prog:
					best_prog = p
					best = e
	return best

func state_ints() -> Array[int]:
	return [id, 1 if alive else 0, cell.x, cell.y, owner_id, _cd_left]
