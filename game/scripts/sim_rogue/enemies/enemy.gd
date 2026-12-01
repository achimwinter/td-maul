class_name RogueEnemy
extends RogueSimEntity
## Gegner läuft auf einer Straße, exakt `speed` (Fixed-Point-Kacheln/s; Standard 1 Kachel/s).

var road: Array
var road_index := 0       ## Index der Straße in RogueMapDef.roads (Hash/Snapshot)
var idx := 0              ## aktuelle Kachel auf der Straße
var sub := 0              ## Fortschritt zur nächsten Kachel, 0..999
var hp: int
var max_hp: int            ## nur für die Anzeige (Lebensbalken)
var speed: int            ## Fixed-Kacheln/s (1000 = 1 Kachel/s)
var _rem := 0              ## Rest der Geschwindigkeit/TICKS_PER_SECOND (exakt, nichts geht verloren)
var damage: int
var x: int
var y: int

func _init(p_road: Array = [], p_hp := 0, p_speed := 1000, p_damage := 1, p_road_index := 0) -> void:
	road = p_road
	road_index = p_road_index
	hp = p_hp
	max_hp = p_hp
	speed = p_speed
	damage = p_damage
	if not road.is_empty():
		_update_pos()

func kind() -> String:
	return "enemy"

func step(world: RogueSimWorld) -> void:
	_rem += speed
	sub += _rem / RogueSimWorld.TICKS_PER_SECOND
	_rem %= RogueSimWorld.TICKS_PER_SECOND
	while sub >= Fx.ONE:
		sub -= Fx.ONE
		idx += 1
		if idx >= road.size() - 1:
			world.base_hp -= damage
			alive = false
			world.events.append({"type": "enemy_reached_base", "id": id, "x": x, "y": y})
			return
	_update_pos()

## Für Tests/Werkzeuge: Position auf der Straße setzen.
func set_road_index(i: int) -> void:
	idx = i
	sub = 0
	_update_pos()

func _update_pos() -> void:
	# == Kachelmitte a + (Mitte b - Mitte a) * sub / ONE, ohne Zwischenobjekte (Hotpath). Division schneidet zur Null ab.
	var a: Vector2i = road[idx]
	var b: Vector2i = road[mini(idx + 1, road.size() - 1)]
	x = a.x * Fx.ONE + Fx.ONE / 2 + (b.x - a.x) * sub
	y = a.y * Fx.ONE + Fx.ONE / 2 + (b.y - a.y) * sub

## Fortschritt entlang der Straße (nur zur Anzeige/Statistik).
func progress() -> int:
	return idx * Fx.ONE + sub

func take_damage(world: RogueSimWorld, amount: int) -> void:
	if not alive:
		return
	hp -= amount
	if hp <= 0:
		alive = false
		world.note_death()
		world.events.append({"type": "enemy_died", "id": id, "x": x, "y": y})
		world.on_enemy_killed(self)

func state_ints() -> Array[int]:
	return [id, 1 if alive else 0, hp, idx, sub, _rem, road_index]

func to_dict() -> Dictionary:
	var d := super.to_dict()
	d.merge({"road": road_index, "idx": idx, "sub": sub, "hp": hp, "max_hp": max_hp, "spd": speed, "rem": _rem,
		"dmg": damage, "x": x, "y": y})
	return d

func load_dict(d: Dictionary) -> void:
	super.load_dict(d)
	idx = d["idx"]
	sub = d["sub"]
	hp = d["hp"]
	max_hp = d["max_hp"]
	speed = d["spd"]
	_rem = d["rem"]
	damage = d["dmg"]
	x = d["x"]
	y = d["y"]
