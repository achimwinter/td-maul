class_name Enemy
extends SimEntity
## Gegner läuft entlang der Wegpunkte. Alle Werte Fixed-Point/Integer.

var def_id: String
var hp: int
var speed_per_tick: int
var damage: int
var bounty: int
var x: int
var y: int
var next_wp: int = 1

func _init(def: Dictionary = {}, map: MapDef = null) -> void:
	if def.is_empty():
		return
	def_id = def["id"]
	hp = def["hp"]
	speed_per_tick = def["speed"] / SimWorld.TICKS_PER_SECOND
	damage = def["damage"]
	bounty = def["bounty"]
	var start := MapDef.cell_center(map.waypoints[0])
	x = start.x
	y = start.y

func kind() -> String:
	return "enemy"

func step(world: SimWorld) -> void:
	var target := MapDef.cell_center(world.map.waypoints[next_wp])
	var dx := target.x - x
	var dy := target.y - y
	var dist := Fx.length(dx, dy)
	if dist <= speed_per_tick:
		x = target.x
		y = target.y
		next_wp += 1
		if next_wp >= world.map.waypoints.size():
			world.base_hp -= damage
			alive = false
	else:
		x += dx * speed_per_tick / dist
		y += dy * speed_per_tick / dist

## Fortschritt auf dem Pfad (größer = näher an der Basis). Für Targeting.
func progress(world: SimWorld) -> int:
	var t := MapDef.cell_center(world.map.waypoints[mini(next_wp, world.map.waypoints.size() - 1)])
	return next_wp * 1000000 - Fx.length(t.x - x, t.y - y)

func take_damage(world: SimWorld, amount: int) -> void:
	hp -= amount
	if hp <= 0 and alive:
		alive = false
		world.gold += bounty

func state_ints() -> Array[int]:
	return [id, 1 if alive else 0, hp, x, y, next_wp]
