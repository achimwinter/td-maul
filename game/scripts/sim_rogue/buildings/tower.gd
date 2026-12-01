class_name RogueTower
extends RogueBuilding
## Turm. Modus "single": trifft den nächsten Gegner. Modus "area": Flächenschaden um den nächsten Gegner.
## Treffer sofort (Hitscan).

var mode: String
var damage: int
var range_fx: int
var radius_fx: int
var dmg_rem := 0                   ## Rest-Akkumulator (0..999) des Level-up-Schadensbonus, verlustfreie Rundung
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

func step(world: RogueSimWorld) -> void:
	if not _tick_cooldown():
		return
	if world.enemies.is_empty():
		return
	var target := world.nearest_enemy(x, y, range_fx)   # Gleichstand: kleinste id
	if target == null:
		return
	last_target = Vector2i(target.x, target.y)
	# Schaden * Promille + Rest: Bruchteile gehen nicht verloren, Mittel = damage * permille / 1000.
	# damage <= 2^40, permille < 2^23 => Produkt < 2^63.
	var scaled := mini(damage, Fx.SAT) * world.damage_permille(mode) + dmg_rem
	var dmg := mini(scaled / 1000, Fx.SAT)
	dmg_rem = scaled % 1000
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
			return {"ok": true, "from": damage, "to": RogueBuilding.boost(damage, cfg["power_permille"])}
		"range":
			return {"ok": true, "from": range_fx, "to": RogueBuilding.boost(range_fx, cfg["range_permille"], RogueBuilding.RANGE_CAP)}
	return super.preview_upgrade(stat, cfg)

func _set_upgraded(stat: String, value: int, cfg: Dictionary) -> void:
	match stat:
		"power":
			damage = value
		"range":
			range_fx = value
			if mode == "area":
				radius_fx = RogueBuilding.boost(radius_fx, cfg["range_permille"], RogueBuilding.RANGE_CAP)
		_:
			super._set_upgraded(stat, value, cfg)

func state_ints() -> Array[int]:
	var a: Array[int] = super.state_ints()
	a.append_array([damage, range_fx, radius_fx, dmg_rem])
	return a

func identity_strings() -> Array[String]:
	var a := super.identity_strings()
	a.append(mode)
	return a

func to_dict() -> Dictionary:
	var d := super.to_dict()
	d.merge({"damage": damage, "range": range_fx, "radius": radius_fx, "dmg_rem": dmg_rem})
	return d

func load_dict(d: Dictionary) -> void:
	super.load_dict(d)
	damage = d["damage"]
	range_fx = d["range"]
	radius_fx = d["radius"]
	dmg_rem = d["dmg_rem"]
