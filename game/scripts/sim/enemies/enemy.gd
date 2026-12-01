class_name Enemy
extends SimEntity
## Gegner folgt dem kuerzesten freien Weg (Flowfield, ADR-0016): Kachel `cur` -> `nxt`, Fortschritt `sub`
## (0..999), Teilstrecke `leg` (Checkpoints in fester Reihenfolge, zuletzt das Ziel). Die naechste Kachel
## wird erst bei Ankunft gewaehlt; so wirken Turmaenderungen sofort auf alle Gegner.

var type_id := ""
var type_index := 0
var cur: Vector2i
var nxt: Vector2i
var leg := 0
var sub := 0              ## Fortschritt zur naechsten Kachel, 0..999
var hp: int
var max_hp: int           ## nur fuer die Anzeige (Lebensbalken)
var speed: int            ## Fixed-Kacheln/s (1000 = 1 Kachel/s)
var armor_permille := 0   ## Schadensreduktion je Treffer (mindestens 1 Schaden)
var gold := 0             ## Belohnung beim Kill (geht an den Besitzer des toetenden Turms)
var damage: int           ## Leben, die er am Ziel kostet
var _rem := 0             ## Rest der Geschwindigkeit/TICKS_PER_SECOND (exakt, nichts geht verloren)
var x: int
var y: int

func _init(p_type_index := 0, def: Dictionary = {}, p_hp := 0, spawn := Vector2i.ZERO) -> void:
	if def.is_empty():
		return
	type_index = p_type_index
	type_id = def["id"]
	speed = def["speed"]
	damage = def["damage"]
	gold = def["gold"]
	armor_permille = def["armor_permille"]
	hp = p_hp
	max_hp = p_hp
	cur = spawn
	nxt = spawn

func kind() -> String:
	return "enemy"

## Nach dem Anlegen: Weg wählen (braucht die Karte).
func start(world: SimWorld) -> void:
	nxt = world.map.next_step(leg, cur)
	_update_pos()

func step(world: SimWorld) -> void:
	if nxt == cur:   # eingeschlossen (kann der Bau-Check nicht erzeugen): erneut versuchen
		nxt = world.map.next_step(leg, cur)
		if nxt == cur:
			return
	_rem += speed
	sub += _rem / SimWorld.TICKS_PER_SECOND
	_rem %= SimWorld.TICKS_PER_SECOND
	while sub >= Fx.ONE:
		sub -= Fx.ONE
		cur = nxt
		var targets := world.map.targets()
		while leg < targets.size() and cur == targets[leg]:
			leg += 1
		if leg >= targets.size():
			world.lives -= damage
			alive = false
			x = cur.x * Fx.ONE + Fx.ONE / 2
			y = cur.y * Fx.ONE + Fx.ONE / 2
			world.events.append({"type": "enemy_reached_goal", "id": id, "x": x, "y": y})
			return
		nxt = world.map.next_step(leg, cur)
		if nxt == cur:
			sub = 0
			break
	_update_pos()

func _update_pos() -> void:
	# Kachelmitte cur + (nxt - cur) * sub / ONE (Hotpath, keine Zwischenobjekte)
	x = cur.x * Fx.ONE + Fx.ONE / 2 + (nxt.x - cur.x) * sub
	y = cur.y * Fx.ONE + Fx.ONE / 2 + (nxt.y - cur.y) * sub

func take_damage(world: SimWorld, amount: int, killer_owner: int = -1) -> void:
	if not alive:
		return
	var dmg := maxi(1, amount * (1000 - armor_permille) / 1000)
	hp -= dmg
	if hp <= 0:
		alive = false
		world.note_death()
		world.events.append({"type": "enemy_died", "id": id, "x": x, "y": y, "gold": gold})
		world.on_enemy_killed(self, killer_owner)

func state_ints() -> Array[int]:
	return [id, 1 if alive else 0, hp, cur.x, cur.y, nxt.x, nxt.y, leg, sub, _rem, type_index]

func identity_strings() -> Array[String]:
	return [kind(), type_id]

func to_dict() -> Dictionary:
	var d := super.to_dict()
	d.merge({"type": type_id, "ti": type_index, "cx": cur.x, "cy": cur.y, "nx": nxt.x, "ny": nxt.y, "leg": leg,
		"sub": sub, "hp": hp, "max_hp": max_hp, "rem": _rem})
	return d

func load_dict(d: Dictionary) -> void:
	super.load_dict(d)
	cur = Vector2i(d["cx"], d["cy"])
	nxt = Vector2i(d["nx"], d["ny"])
	leg = d["leg"]
	sub = d["sub"]
	hp = d["hp"]
	max_hp = d["max_hp"]
	_rem = d["rem"]
	_update_pos()
