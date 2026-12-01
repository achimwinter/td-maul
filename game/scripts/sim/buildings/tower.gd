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
	if world.enemies.is_empty():
		return
	var target := world.nearest_enemy(x, y, range_fx)   # Gleichstand: kleinste id
	if target == null:
		return
	last_target = Vector2i(target.x, target.y)
	var dmg := Fx.mulpermille(damage, world.damage_permille(mode))   # saturiert (damage <= 2^40)
	if mode == "area":
		for e in world.enemies_in_radius(target.x, target.y, radius_fx):
			e.take_damage(world, dmg)   # Schaden ist kommutativ => Reihenfolge egal
	else:
		target.take_damage(world, dmg)
	_cd_left = cooldown
	world.fired.append(id)   # nur für die Darstellung (nicht Teil des Hashes)

func preview_upgrade(stat: String, cfg: Dictionary) -> Dictionary:
	match stat:
		"power":
			return {"ok": true, "from": damage, "to": Building.boost(damage, cfg["power_permille"])}
		"range":
			return {"ok": true, "from": range_fx, "to": Building.boost(range_fx, cfg["range_permille"], Building.RANGE_CAP)}
	return super.preview_upgrade(stat, cfg)

func _set_upgraded(stat: String, value: int, cfg: Dictionary) -> void:
	match stat:
		"power":
			damage = value
		"range":
			range_fx = value
			if mode == "area":
				radius_fx = Building.boost(radius_fx, cfg["range_permille"], Building.RANGE_CAP)
		_:
			super._set_upgraded(stat, value, cfg)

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
