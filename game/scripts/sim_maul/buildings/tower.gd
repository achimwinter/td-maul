class_name Tower
extends Building
## Turm (1x1). Modus "single": trifft den nächsten Gegner. "area": Flächenschaden um den nächsten Gegner.
## "slow": Schaden + Verlangsamung. "poison": Schaden + Gift (DoT). "stone": feuert nie (reiner Wegblocker).
## Zielart `targets`: ground (nur Boden) oder both (Boden und Luft); Flieger sind fuer Bodentuerme unsichtbar.
## Treffer sofort (Hitscan). Ein Kill zahlt Gold an den Besitzer des Turms (bei Gift an den Besitzer des Giftturms).

var mode: String
var damage: int
var range_fx: int
var radius_fx: int
var damage_type := "physical"      ## "physical" (Ruestung wirkt) | "magic" (ignoriert Ruestung), Daten
var category := ""                 ## single | splash | slow | special (nur Anzeige/Balancing, Daten)
var faction := ""                  ## spaeter (Paket E): elves | humans | orcs | undead; "" = neutral
var targets := "ground"            ## Zielart (Daten): "ground" = nur Bodeneinheiten, "both" = Boden und Luft
var type_id := ""                  ## Turmtyp (single/area/slow/poison/stone), aus den Daten
var tier := 1                      ## Stufe (Kombinieren: Tier+1)
var slow_permille := 0
var slow_ticks := 0
var poison_dmg := 0
var poison_ticks := 0
var last_target := Vector2i.ZERO   ## nur für die Anzeige (nicht im Hash)

func _init(def: Dictionary = {}, p_cell := Vector2i.ZERO, p_owner := 0) -> void:
	if def.is_empty():
		return
	_setup_base(def, p_cell, p_owner)
	mode = def["mode"]
	damage = def["damage"]
	range_fx = def["range"]
	radius_fx = def["radius"]
	targets = def.get("targets", "ground")
	damage_type = def.get("damage_type", "physical")
	category = def.get("category", "")
	faction = def.get("faction", "")
	type_id = def.get("type", def["id"])
	tier = def.get("tier", 1)
	slow_permille = def.get("slow_permille", 0)
	slow_ticks = def.get("slow_ticks", 0)
	poison_dmg = def.get("poison_dmg", 0)
	poison_ticks = def.get("poison_ticks", 0)

func kind() -> String:
	return "tower"

func step(world: SimWorld) -> void:
	if mode == "stone" or not _tick_cooldown():
		return
	if world.enemies.is_empty():
		return
	var target := world.nearest_enemy(x, y, range_fx, targets == "both")   # Gleichstand: kleinste id
	if target == null:
		return
	last_target = Vector2i(target.x, target.y)
	var dmg := mini(damage, Fx.SAT)
	if mode == "area":
		for e in world.enemies_in_radius(target.x, target.y, radius_fx, targets == "both"):
			e.take_damage(world, dmg, owner_id, damage_type == "magic")   # Schaden ist kommutativ; Kill-Gold geht pro Kill an owner_id
	else:
		target.take_damage(world, dmg, owner_id, damage_type == "magic")
		if target.alive:
			if mode == "slow":
				target.apply_slow(slow_permille, slow_ticks)
			elif mode == "poison":
				target.apply_poison(poison_dmg, poison_ticks, owner_id)
	_cd_left = cooldown
	world.fired.append(id)   # nur für die Darstellung (nicht Teil des Hashes)

func state_ints() -> Array[int]:
	var a: Array[int] = super.state_ints()
	a.append_array([damage, range_fx, radius_fx])
	return a

func identity_strings() -> Array[String]:
	var a := super.identity_strings()
	a.append(mode)
	a.append(targets)
	a.append(damage_type)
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
