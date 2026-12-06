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
var relic_dmg := 1000              ## Relikt-Schadensfaktor (Promille), je Schritt aus der Welt gelesen (kein Zustand)
var damage_type := "physical"      ## "physical" (Ruestung wirkt) | "magic" (ignoriert Ruestung), Daten
var category := ""                 ## single | splash | slow | special (nur Anzeige/Balancing, Daten)
var faction := ""                  ## Fraktion (Paket E): elves | humans | orcs | undead; "" = neutral
var targets := "ground"            ## Zielart (Daten): "ground" = nur Bodeneinheiten, "both" = Boden und Luft
var type_id := ""                  ## Turmtyp (single/area/slow/poison/stone), aus den Daten
var tier := 1                      ## Stufe 1..5 (Upgrade in place)
var path := ""                     ## Spezialisierungspfad ab Stufe 3: "a" | "b" ("" = keiner), aus den Daten
var slow_permille := 0
var slow_ticks := 0
var poison_dmg := 0
var poison_ticks := 0
## Fraktions-Spezialeffekte (alle optional, Daten; 0 = aus). Ganzzahlig, ohne Zustand ausser Daten.
var armor_pierce := 0              ## Promille der Ruestung, die ignoriert werden
var air_bonus := 0                 ## Zusatzschaden (Promille) gegen Flieger
var execute_below := 0             ## Gegner mit HP <= dieser Promillezahl der Max-HP ...
var execute_bonus := 0             ## ... erleiden diesen Zusatzschaden (Promille)
var chain := 0                     ## Kettenschaden: so viele weitere Gegner im `chain_range` um das Ziel ...
var chain_range := 0
var chain_permille := 0            ## ... bekommen diesen Anteil des Schadens
var kill_bonus := 0                ## Gold zusaetzlich an den Besitzer bei jedem Kill dieses Turms
## Meisterstufen (ADR-0024, alle optional, 0 = aus):
var multi := 0                     ## Mehrfachschuss: so viele weitere Gegner in Reichweite bekommen den vollen Treffer
var aura_slow := 0                 ## Aura: alle Gegner in Reichweite werden periodisch um diese Promille verlangsamt
var kill_bonus_permille := 0       ## zusaetzliches Gold bei jedem Kill dieses Turms: Promille des Kill-Golds des Gegners
var kills := 0                     ## Kills dieses Turms (Freischaltung von Meisterstufen), bleibt beim Upgrade erhalten, im Hash/Snapshot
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
	path = def.get("path", "")
	slow_permille = def.get("slow_permille", 0)
	slow_ticks = def.get("slow_ticks", 0)
	poison_dmg = def.get("poison_dmg", 0)
	poison_ticks = def.get("poison_ticks", 0)
	armor_pierce = def.get("armor_pierce_permille", 0)
	air_bonus = def.get("air_bonus_permille", 0)
	execute_below = def.get("execute_below_permille", 0)
	execute_bonus = def.get("execute_bonus_permille", 0)
	chain = def.get("chain", 0)
	chain_range = def.get("chain_range", 0)
	chain_permille = def.get("chain_permille", 0)
	kill_bonus = def.get("kill_bonus", 0)
	multi = def.get("multi", 0)
	aura_slow = def.get("aura_slow_permille", 0)
	kill_bonus_permille = def.get("kill_bonus_permille", 0)

func kind() -> String:
	return "tower"

## Aura-Takt (Ticks) und Dauer der Verlangsamung (ueberlappt, damit sie lueckenlos wirkt).
const AURA_PERIOD := 10
const AURA_SLOW_TICKS := 14

func step(world: SimWorld) -> void:
	relic_dmg = world.relic_permille("damage")
	var reach := mini(Building.RANGE_CAP, range_fx * world.relic_permille("range") / 1000)
	if aura_slow > 0 and (world.tick + id) % AURA_PERIOD == 0 and not world.enemies.is_empty():
		for e in world.enemies_in_radius(x, y, reach, targets == "both"):
			e.apply_slow(aura_slow, AURA_SLOW_TICKS)
	if mode == "stone" or not _tick_cooldown():
		return
	if world.enemies.is_empty():
		return
	var target := world.nearest_enemy(x, y, reach, targets == "both")   # Gleichstand: kleinste id
	if target == null:
		return
	last_target = Vector2i(target.x, target.y)
	var both := targets == "both"
	if mode == "area":
		for e in world.enemies_in_radius(target.x, target.y, radius_fx, both):
			_hit(world, e, true)   # Schaden ist kommutativ; Kill-Gold geht pro Kill an owner_id
	else:
		_hit(world, target, true)
		if chain > 0:
			_chain(world, target, both)
		if multi > 0:
			_multi(world, target, both, reach)
	_cd_left = cooldown
	world.fired.append(id)   # nur für die Darstellung (nicht Teil des Hashes)

## Schaden dieses Turms gegen `e` (Zielart-/Zustandsboni, ganzzahlig, mindestens 1).
func damage_vs(e: Enemy) -> int:
	var d := mini(damage, Fx.SAT)
	if relic_dmg != 1000:
		d = d * relic_dmg / 1000
	if air_bonus > 0 and e.flying:
		d = d * (1000 + air_bonus) / 1000
	if execute_below > 0 and e.hp * 1000 <= e.max_hp * execute_below:
		d = d * (1000 + execute_bonus) / 1000
	return d

## Ein Treffer: Schaden (mit Ruestungsdurchschlag), Kill-Bonus, bei `effects` zusaetzlich Verlangsamung/Gift.
func _hit(world: SimWorld, e: Enemy, effects: bool, permille := 1000) -> void:
	var dmg := damage_vs(e)
	if permille != 1000:
		dmg = maxi(1, dmg * permille / 1000)
	e.take_damage(world, dmg, owner_id, damage_type == "magic", armor_pierce)
	if not e.alive:
		kills = mini(Fx.SAT, kills + 1)
		if kill_bonus > 0:
			world.grant_gold(owner_id, kill_bonus)
		if kill_bonus_permille > 0:
			world.grant_gold(owner_id, e.gold * kill_bonus_permille / 1000)
	elif effects:
		if mode == "slow" or slow_permille > 0:
			e.apply_slow(slow_permille, slow_ticks)
		if mode == "poison" or poison_dmg > 0:
			e.apply_poison(poison_dmg, poison_ticks, owner_id)

## Kettenschaden: die `chain` naechsten weiteren Gegner (Abstand, dann id) um `target`, je mit `chain_permille` Schaden.
func _chain(world: SimWorld, target: Enemy, air_ok: bool) -> void:
	var near := world.enemies_in_radius(target.x, target.y, chain_range, air_ok)
	var cand: Array[Enemy] = []
	for e in near:
		if e.id != target.id and e.alive:
			cand.append(e)
	cand.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		var da := (a.x - target.x) * (a.x - target.x) + (a.y - target.y) * (a.y - target.y)
		var db := (b.x - target.x) * (b.x - target.x) + (b.y - target.y) * (b.y - target.y)
		return da < db if da != db else a.id < b.id)
	for i in mini(chain, cand.size()):
		_hit(world, cand[i], false, chain_permille)

## Mehrfachschuss: die `multi` naechsten weiteren Gegner in Reichweite (Abstand zum Turm, dann id), voller Treffer samt Effekten.
func _multi(world: SimWorld, target: Enemy, air_ok: bool, reach: int) -> void:
	var cand: Array[Enemy] = []
	for e in world.enemies_in_radius(x, y, reach, air_ok):
		if e.id != target.id and e.alive:
			cand.append(e)
	cand.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		var da := (a.x - x) * (a.x - x) + (a.y - y) * (a.y - y)
		var db := (b.x - x) * (b.x - x) + (b.y - y) * (b.y - y)
		return da < db if da != db else a.id < b.id)
	for i in mini(multi, cand.size()):
		_hit(world, cand[i], true)

func state_ints() -> Array[int]:
	var a: Array[int] = super.state_ints()
	a.append_array([damage, range_fx, radius_fx, kills])
	return a

func identity_strings() -> Array[String]:
	var a := super.identity_strings()
	a.append(mode)
	a.append(targets)
	a.append(damage_type)
	return a

func to_dict() -> Dictionary:
	var d := super.to_dict()
	d.merge({"damage": damage, "range": range_fx, "radius": radius_fx, "kills": kills})
	return d

func load_dict(d: Dictionary) -> void:
	super.load_dict(d)
	damage = d["damage"]
	range_fx = d["range"]
	radius_fx = d["radius"]
	kills = d["kills"]
