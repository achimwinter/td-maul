class_name Enemy
extends SimEntity
## Gegner folgt dem kuerzesten freien Weg (Flowfield, ADR-0016): Kachel `cur` -> `nxt`, Fortschritt `sub`
## (0..999), Teilstrecke `leg` (Checkpoints in fester Reihenfolge, zuletzt das Ziel). Die naechste Kachel
## wird erst bei Ankunft gewaehlt; so wirken Turmaenderungen sofort auf alle Gegner.

const POISON_PERIOD := 10   ## Ticks zwischen zwei Giftschaeden (0,5 s)

var flying := false       ## Flieger: ignoriert Maze/Tuerme/Felsen, fliegt Luftlinie ueber die Checkpoints (Daten: flying)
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
var slow_pm := 0          ## aktive Verlangsamung (Promille der Geschwindigkeit, die wegfallen) ...
var slow_left := 0        ## ... noch so viele Ticks
var poison_dmg := 0       ## Gift: Schaden je Giftperiode ...
var poison_left := 0      ## ... noch so viele Ticks
var poison_owner := -1    ## Besitzer des Giftturms (bekommt das Kill-Gold)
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
	flying = def.get("flying", false)
	hp = p_hp
	max_hp = p_hp
	cur = spawn
	nxt = spawn

func kind() -> String:
	return "enemy"

## Nach dem Anlegen: Weg wählen (braucht die Karte).
func start(world: SimWorld) -> void:
	if flying:
		nxt = cur
		_update_pos()
		return
	nxt = world.map.next_step(leg, cur)
	_update_pos()

## Verlangsamung: die staerkere gewinnt, gleich starke verlaengert (nur Turm-Modus "slow").
func apply_slow(pm: int, ticks: int) -> void:
	if slow_left <= 0 or pm > slow_pm:
		slow_pm = pm
		slow_left = ticks
	elif pm == slow_pm:
		slow_left = maxi(slow_left, ticks)

## Gift: staerkeres Gift ersetzt das schwaechere, gleich starkes verlaengert (nur Turm-Modus "poison").
func apply_poison(dmg: int, ticks: int, owner_id: int) -> void:
	if poison_left <= 0 or dmg > poison_dmg:
		poison_dmg = dmg
		poison_left = ticks
		poison_owner = owner_id
	elif dmg == poison_dmg:
		poison_left = maxi(poison_left, ticks)

func step(world: SimWorld) -> void:
	if poison_left > 0:
		poison_left -= 1
		if poison_left % POISON_PERIOD == 0:
			take_damage(world, poison_dmg, poison_owner, true)   # Gift ist magisch: ignoriert Ruestung
			if not alive:
				return
	var spd := speed
	if slow_left > 0:
		slow_left -= 1
		spd = maxi(1, speed * (1000 - slow_pm) / 1000)
	if flying:
		_fly(world, spd)
		return
	if nxt == cur:   # eingeschlossen (kann der Bau-Check nicht erzeugen): erneut versuchen
		nxt = world.map.next_step(leg, cur)
		if nxt == cur:
			return
	_rem += spd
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

## Flug: Luftlinie zur Mitte des naechsten Teilziels (Checkpoints in Reihenfolge, zuletzt das Ziel). Reine Integer-Mathe
## (Fx.isqrt); Schrittweite je Tick exakt aus der Geschwindigkeit (Rest in `_rem`).
func _fly(world: SimWorld, spd: int) -> void:
	_rem += spd
	var stepl := _rem / SimWorld.TICKS_PER_SECOND
	_rem %= SimWorld.TICKS_PER_SECOND
	var targets := world.map.targets()
	while stepl > 0 and leg < targets.size():
		var tc := MapDef.cell_center(targets[leg])
		var dx := tc.x - x
		var dy := tc.y - y
		var dist := Fx.length(dx, dy)
		if dist <= stepl:
			x = tc.x
			y = tc.y
			stepl -= dist
			leg += 1
		else:
			x += dx * stepl / dist
			y += dy * stepl / dist
			stepl = 0
	cur = Vector2i(x / Fx.ONE, y / Fx.ONE)
	nxt = cur
	if leg >= targets.size():
		world.lives -= damage
		alive = false
		world.events.append({"type": "enemy_reached_goal", "id": id, "x": x, "y": y})

func _update_pos() -> void:
	# Kachelmitte cur + (nxt - cur) * sub / ONE (Hotpath, keine Zwischenobjekte)
	x = cur.x * Fx.ONE + Fx.ONE / 2 + (nxt.x - cur.x) * sub
	y = cur.y * Fx.ONE + Fx.ONE / 2 + (nxt.y - cur.y) * sub

## Schaden: physisch wird um `armor_permille` reduziert (mindestens 1), magisch (`magic`) ignoriert die Ruestung.
## `pierce` (Promille, 0..1000): Anteil der Ruestung, der ignoriert wird (Fraktionsturm-Effekt). Ganzzahlig.
func take_damage(world: SimWorld, amount: int, killer_owner: int = -1, magic := false, pierce := 0) -> void:
	if not alive:
		return
	var armor := armor_permille * (1000 - pierce) / 1000 if pierce > 0 else armor_permille
	var dmg := maxi(1, amount) if magic else maxi(1, amount * (1000 - armor) / 1000)
	hp -= dmg
	if hp <= 0:
		alive = false
		world.note_death()
		world.events.append({"type": "enemy_died", "id": id, "x": x, "y": y, "gold": gold})
		world.on_enemy_killed(self, killer_owner)

func state_ints() -> Array[int]:
	return [id, 1 if alive else 0, hp, cur.x, cur.y, nxt.x, nxt.y, leg, sub, _rem, type_index,
		slow_pm, slow_left, poison_dmg, poison_left, poison_owner, gold, x, y]

func identity_strings() -> Array[String]:
	return [kind(), type_id]

func to_dict() -> Dictionary:
	var d := super.to_dict()
	d.merge({"type": type_id, "ti": type_index, "cx": cur.x, "cy": cur.y, "nx": nxt.x, "ny": nxt.y, "leg": leg,
		"sub": sub, "hp": hp, "max_hp": max_hp, "rem": _rem,
		"slow_pm": slow_pm, "slow_left": slow_left, "poison_dmg": poison_dmg, "poison_left": poison_left,
		"poison_owner": poison_owner, "gold": gold, "x": x, "y": y})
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
	slow_pm = d["slow_pm"]
	slow_left = d["slow_left"]
	poison_dmg = d["poison_dmg"]
	poison_left = d["poison_left"]
	poison_owner = d["poison_owner"]
	gold = d["gold"]
	if flying:
		x = d["x"]
		y = d["y"]
	else:
		_update_pos()
