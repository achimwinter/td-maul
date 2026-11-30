class_name Building
extends SimEntity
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
	var c := MapDef.cell_center(cell)
	x = c.x
	y = c.y
	cooldown = def["cooldown"]

func _tick_cooldown() -> bool:  ## true, wenn bereit zu handeln
	if _cd_left > 0:
		_cd_left -= 1
		return false
	return true

func state_ints() -> Array[int]:
	return [id, 1 if alive else 0, cell.x, cell.y, level, _cd_left, cooldown]
