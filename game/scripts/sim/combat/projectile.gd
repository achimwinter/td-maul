class_name Projectile
extends SimEntity
## Verfolgendes Projektil. Verschwindet, wenn das Ziel nicht mehr existiert.

var x: int
var y: int
var target_id: int
var damage: int
var speed: int

func _init(p_x := 0, p_y := 0, p_target := 0, p_damage := 0, p_speed := 0) -> void:
	x = p_x
	y = p_y
	target_id = p_target
	damage = p_damage
	speed = p_speed

func kind() -> String:
	return "projectile"

func step(world: SimWorld) -> void:
	var t := world.get_entity(target_id) as Enemy
	if t == null or not t.alive:
		alive = false
		return
	var dx := t.x - x
	var dy := t.y - y
	var dist := Fx.length(dx, dy)
	if dist <= speed:
		t.take_damage(world, damage)
		alive = false
	else:
		x += dx * speed / dist
		y += dy * speed / dist

func state_ints() -> Array[int]:
	return [id, 1 if alive else 0, x, y, target_id]
