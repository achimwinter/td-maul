class_name SoloTickSource
extends TickSource
## Solo: Commands werden lokal fuer world.tick + input_delay eingeplant, Ticks laufen sofort.

var _seq := 0

func submit_local(c: Command) -> void:
	c.player_id = 0
	c.tick = world.tick + input_delay
	c.seq = _seq
	_seq += 1
	world.submit(c)

func try_step() -> bool:
	if world == null or world.is_lost():
		return false
	world.step()
	return true
