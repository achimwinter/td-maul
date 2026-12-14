class_name BuyUpgradeCommand
extends Command
## Naechste Stufe des Upgrades `upgrade` (Id aus den Daten, z.B. "up_hero_damage") fuer den eigenen Spieler kaufen.

var upgrade := ""

func type_name() -> String:
	return "hero_upgrade"

func apply(sim: SimBase) -> void:
	(sim as HeroWorld).try_upgrade(player_id, upgrade)

func _to_payload() -> Dictionary:
	return {"id": upgrade}

func _valid_payload(d: Dictionary) -> bool:
	return Command.ok_str(d, "id")

func _from_payload(d: Dictionary) -> void:
	upgrade = d["id"]

static func make(p_player: int, p_tick: int, p_seq: int, p_upgrade: String) -> BuyUpgradeCommand:
	var c := BuyUpgradeCommand.new()
	c.player_id = p_player
	c.tick = p_tick
	c.seq = p_seq
	c.upgrade = p_upgrade
	return c
