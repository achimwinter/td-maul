class_name UpgradeCommand
extends Command
## Eigenen Turm auf der Kachel `cell` gegen Gold in place auf die naechste Stufe verbessern (max. Stufe 5, ADR-0022/0023).
## `path` ("a"|"b") waehlt bei Stufe 2 -> 3 den dauerhaften Spezialisierungspfad, sonst "".
## Nur in der Bauphase und nur im eigenen Bereich (wie Bauen); sonst Event "upgrade_rejected" mit Grund.

var cell: Vector2i = Vector2i.ZERO
var path: String = ""

func type_name() -> String:
	return "upgrade"

func apply(sim: SimBase) -> void:
	var world := sim as SimWorld
	world.try_upgrade(player_id, cell, path)

func _to_payload() -> Dictionary:
	return {"cx": cell.x, "cy": cell.y, "pa": path}

func _valid_payload(d: Dictionary) -> bool:
	return Command.ok_int(d, "cx", -100000, 100000) and Command.ok_int(d, "cy", -100000, 100000) \
		and d.get("pa") is String and d["pa"] in ["", "a", "b"]

func _from_payload(d: Dictionary) -> void:
	cell = Vector2i(int(d["cx"]), int(d["cy"]))
	path = d["pa"]

static func make(p_player: int, p_tick: int, p_seq: int, p_cell: Vector2i, p_path := "") -> UpgradeCommand:
	var c := UpgradeCommand.new()
	c.player_id = p_player
	c.tick = p_tick
	c.seq = p_seq
	c.cell = p_cell
	c.path = p_path
	return c
