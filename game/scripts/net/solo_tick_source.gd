class_name SoloTickSource
extends TickSource
## Solo: Commands werden lokal fuer world.tick + input_delay eingeplant, Ticks laufen sofort.
## Wegrechnende Commands (Command.field_cost) werden hoechstens MAX_HEAVY_PER_TICK je Tick eingeplant, der
## Rest rutscht in die naechsten Ticks (Reihenfolge bleibt): schnelle Klicks erreichen so nie das Sim-Budget.

var _seq := 0
var _last_tick := 0               ## spaeter als dieser Tick plant nichts frueher (Reihenfolge)
var _heavy: Dictionary = {}       ## Tick -> Anzahl wegrechnender Commands

func submit_local(c: Command) -> void:
	c.player_id = 0
	c.seq = _seq
	_seq += 1
	var t := maxi(world.tick + input_delay, _last_tick)
	if c.field_cost() > 0:
		while _heavy.get(t, 0) + c.field_cost() > Command.MAX_HEAVY_PER_TICK:
			t += 1
		_heavy[t] = _heavy.get(t, 0) + c.field_cost()
	_last_tick = t
	c.tick = t
	_prune()
	world.submit(c)

## Pause (Tempo 0): Command sofort wirksam, ohne Tick (SimBase.apply_commands_frozen). Ohne Modus-Unterstuetzung
## bleibt der Command fuer den naechsten Tick vorgemerkt. false nur, wenn die Welt ihn nicht annimmt.
func submit_frozen(c: Command) -> bool:
	c.player_id = 0
	c.seq = _seq
	_seq += 1
	c.tick = world.tick
	if not world.submit(c):
		return false
	_last_tick = maxi(_last_tick, world.tick)
	world.apply_commands_frozen()
	return true

func _prune() -> void:
	for k in _heavy.keys():
		if k < world.tick:
			_heavy.erase(k)

func try_step() -> bool:
	if world == null or world.is_lost():
		return false
	world.step()
	return true
