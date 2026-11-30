class_name Tower
extends Building
## Turm. Modus "single": trifft den nächsten Gegner. Modus "area": Flächenschaden um den nächsten Gegner.
## Treffer sofort (Hitscan).

var mode: String
var damage: int
var range_fx: int
var radius_fx: int
var last_target := Vector2i.ZERO   ## nur für die Anzeige (nicht im Hash)

func _init(def: Dictionary = {}, p_cell := Vector2i.ZERO, p_owner := 0) -> void:
	if def.is_empty():
		return
	_setup_base(def, p_cell, p_owner)
	mode = def["mode"]
	damage = def["damage"]
	range_fx = def["range"]
	radius_fx = def["radius"]

func kind() -> String:
	return "tower"

func step(world: SimWorld) -> void:
	if not _tick_cooldown():
		return
	var target := _nearest_enemy(world)
	if target == null:
		return
	last_target = Vector2i(target.x, target.y)
	var dmg := damage * world.damage_permille(mode) / 1000
	if mode == "area":
		var r2 := radius_fx * radius_fx
		var tx := target.x
		var ty := target.y
		for e in world.entities:
			if e is Enemy and e.alive:
				var dx: int = e.x - tx
				var dy: int = e.y - ty
				if dx * dx + dy * dy <= r2:
					e.take_damage(world, dmg)
	else:
		target.take_damage(world, dmg)
	_cd_left = cooldown
	world.fired.append(id)   # nur für die Darstellung (nicht Teil des Hashes)

func apply_upgrade(stat: String, cfg: Dictionary) -> bool:
	match stat:
		"power":
			damage = Building.boost(damage, cfg["power_permille"])
		"range":
			range_fx = Building.boost(range_fx, cfg["range_permille"], Building.RANGE_CAP)
			if mode == "area":
				radius_fx = Building.boost(radius_fx, cfg["range_permille"], Building.RANGE_CAP)
		_:
			return super.apply_upgrade(stat, cfg)
	level += 1
	return true

func _nearest_enemy(world: SimWorld) -> Enemy:
	var best: Enemy = null
	var best_d2 := range_fx * range_fx + 1
	for e in world.entities:  # id aufsteigend => bei Gleichstand gewinnt die kleinste id
		if e is Enemy and e.alive:
			var dx: int = e.x - x
			var dy: int = e.y - y
			var d2 := dx * dx + dy * dy
			if d2 < best_d2:
				best_d2 = d2
				best = e
	return best

func state_ints() -> Array[int]:
	var a: Array[int] = super.state_ints()
	a.append_array([damage, range_fx, radius_fx])
	return a

func identity_strings() -> Array[String]:
	var a := super.identity_strings()
	a.append(mode)
	return a

func to_dict() -> Dictionary:
	var d := super.to_dict()
	d.merge({"damage": damage, "range": range_fx, "radius": radius_fx})
	return d

func load_dict(d: Dictionary) -> void:
	super.load_dict(d)
	damage = d["damage"]
	range_fx = d["range"]
	radius_fx = d["radius"]
