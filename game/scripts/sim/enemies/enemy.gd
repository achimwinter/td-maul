class_name Enemy
extends SimEntity
## Gegner läuft auf einer Straße, exakt `speed` (Fixed-Point-Kacheln/s; Standard 1 Kachel/s).

var road: Array
var idx := 0              ## aktuelle Kachel auf der Straße
var sub := 0              ## Fortschritt zur nächsten Kachel, 0..999
var hp: int
var max_hp: int            ## nur für die Anzeige (Lebensbalken)
var speed_per_tick: int
var damage: int
var x: int
var y: int

func _init(p_road: Array = [], p_hp := 0, p_speed := 1000, p_damage := 1) -> void:
	road = p_road
	hp = p_hp
	max_hp = p_hp
	speed_per_tick = p_speed / SimWorld.TICKS_PER_SECOND
	damage = p_damage
	if not road.is_empty():
		_update_pos()

func kind() -> String:
	return "enemy"

func step(world: SimWorld) -> void:
	sub += speed_per_tick
	while sub >= Fx.ONE:
		sub -= Fx.ONE
		idx += 1
		if idx >= road.size() - 1:
			world.base_hp -= damage
			alive = false
			return
	_update_pos()

## Für Tests/Werkzeuge: Position auf der Straße setzen.
func set_road_index(i: int) -> void:
	idx = i
	sub = 0
	_update_pos()

func _update_pos() -> void:
	var a := MapDef.cell_center(road[idx])
	var b := MapDef.cell_center(road[mini(idx + 1, road.size() - 1)])
	x = a.x + (b.x - a.x) * sub / Fx.ONE
	y = a.y + (b.y - a.y) * sub / Fx.ONE

## Fortschritt entlang der Straße (nur zur Anzeige/Statistik).
func progress() -> int:
	return idx * Fx.ONE + sub

func take_damage(world: SimWorld, amount: int) -> void:
	if not alive:
		return
	hp -= amount
	if hp <= 0:
		alive = false
		world.on_enemy_killed(self)

func state_ints() -> Array[int]:
	return [id, 1 if alive else 0, hp, idx, sub]

func to_dict() -> Dictionary:
	var d := super.to_dict()
	d.merge({"idx": idx, "sub": sub, "hp": hp, "max_hp": max_hp, "spt": speed_per_tick,
		"dmg": damage, "x": x, "y": y})
	return d

func load_dict(d: Dictionary) -> void:
	super.load_dict(d)
	idx = d["idx"]
	sub = d["sub"]
	hp = d["hp"]
	max_hp = d["max_hp"]
	speed_per_tick = d["spt"]
	damage = d["dmg"]
	x = d["x"]
	y = d["y"]
