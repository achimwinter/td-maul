class_name RogueUtility
extends RogueBuilding
## Hilfsgebäude: erzeugt nach jedem Cooldown Gold oder EXP.

var produces: String
var amount: int

func _init(def: Dictionary = {}, p_cell := Vector2i.ZERO, p_owner := 0) -> void:
	if def.is_empty():
		return
	_setup_base(def, p_cell, p_owner)
	produces = def["produces"]
	amount = def["amount"]
	_cd_left = cooldown + 1   # erster Ertrag cooldown Ticks nach dem Bau (Bau-Tick zählt mit)

func kind() -> String:
	return "utility"

func step(world: RogueSimWorld) -> void:
	if not _tick_cooldown():
		return
	if produces == "gold":
		world.gold += amount
	else:
		world.exp += amount
	world.events.append({"type": "utility_produced", "id": id, "kind": produces, "amount": amount})
	_cd_left = cooldown

func preview_upgrade(stat: String, cfg: Dictionary) -> Dictionary:
	if stat == "power":
		return {"ok": true, "from": amount, "to": RogueBuilding.boost(amount, cfg["power_permille"])}
	return super.preview_upgrade(stat, cfg)   # "range" gibt es für Hilfsgebäude nicht

func _set_upgraded(stat: String, value: int, cfg: Dictionary) -> void:
	if stat == "power":
		amount = value
	else:
		super._set_upgraded(stat, value, cfg)

func state_ints() -> Array[int]:
	var a: Array[int] = super.state_ints()
	a.append(amount)
	return a

func identity_strings() -> Array[String]:
	var a := super.identity_strings()
	a.append(produces)
	return a

func to_dict() -> Dictionary:
	var d := super.to_dict()
	d["amount"] = amount
	return d

func load_dict(d: Dictionary) -> void:
	super.load_dict(d)
	amount = d["amount"]
