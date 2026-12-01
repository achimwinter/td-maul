class_name RogueBuilding
extends RogueSimEntity
## Basis für Türme und Hilfsgebäude: Kachel, Cooldown, Upgrade-Stufe.

var def_id: String
var cell: Vector2i
var owner_id: int
var x: int
var y: int
var cooldown: int
var level := 0              ## Anzahl Upgrades (bestimmt Upgrade-Preis)
var _cd_left := 0

func _setup_base(def: Dictionary, p_cell: Vector2i, p_owner: int) -> void:
	def_id = def["id"]
	cell = p_cell
	owner_id = p_owner
	var c := RogueMapDef.cell_center(cell)
	x = c.x
	y = c.y
	cooldown = def["cooldown"]

## true, wenn bereit zu handeln. `_cd_left` zählt die Ticks bis zur nächsten Aktion: Wer in
## Tick T handelt und `_cd_left = cooldown` setzt, handelt wieder in Tick T + cooldown (Periode = cooldown).
func _tick_cooldown() -> bool:
	if _cd_left > 0:
		_cd_left -= 1
		return _cd_left == 0
	return true

func state_ints() -> Array[int]:
	return [id, 1 if alive else 0, cell.x, cell.y, level, _cd_left, cooldown]

func identity_strings() -> Array[String]:
	return [kind(), def_id, str(owner_id)]

func to_dict() -> Dictionary:
	var d := super.to_dict()
	d.merge({"def": def_id, "cx": cell.x, "cy": cell.y, "owner": owner_id,
		"level": level, "cooldown": cooldown, "cd_left": _cd_left})
	return d

func load_dict(d: Dictionary) -> void:
	super.load_dict(d)
	level = d["level"]
	cooldown = d["cooldown"]
	_cd_left = d["cd_left"]

## Vorschau eines Upgrades ohne Wirkung: {"ok": bool, "from": int, "to": int}. Einheit je stat: Schaden/Ertrag (int),
## Reichweite (Fixed-Point), Cooldown (Ticks). Einzige Quelle der Formeln (auch für HUD-Anzeige).
func preview_upgrade(stat: String, cfg: Dictionary) -> Dictionary:
	if stat == "cooldown":
		var lowest: int = cfg["min_cooldown"]
		if cooldown <= lowest:
			return {"ok": false, "from": cooldown, "to": cooldown}
		return {"ok": true, "from": cooldown,
			"to": maxi(lowest, mini(cooldown - 1, cooldown * int(cfg["cooldown_permille"]) / 1000))}
	return {"ok": false, "from": 0, "to": 0}

## Upgrade anwenden. stat: "power" | "cooldown" | "range". false = nicht möglich (keine Kosten).
func apply_upgrade(stat: String, cfg: Dictionary) -> bool:
	var p := preview_upgrade(stat, cfg)
	if not p["ok"]:
		return false
	_set_upgraded(stat, p["to"], cfg)
	level += 1
	return true

func _set_upgraded(stat: String, value: int, _cfg: Dictionary) -> void:
	if stat == "cooldown":
		cooldown = value
		_cd_left = mini(_cd_left, cooldown)

## Wert um `permille` erhöhen (mindestens +1), saturiert bei `cap` (Standard Fx.SAT).
static func boost(v: int, permille: int, cap := Fx.SAT) -> int:
	return mini(cap, maxi(v + 1, Fx.mulpermille(v, permille)))

## Obergrenze für Reichweite/Radius (Fixed-Point, = 1000 Kacheln): hält Distanzquadrate in int64.
const RANGE_CAP := 1000000
