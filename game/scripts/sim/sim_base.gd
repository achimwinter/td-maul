class_name SimBase
extends RefCounted
## Schnittstelle jeder Spiel-Simulation (ADR-0019). Netzschicht (`LockstepSession`), `LevelRunner` und
## Modus-Registry kennen nur diese Basis; die Regeln stecken in `sim_<modus>/SimWorld`.
## Eine Sim ist node-frei, tickbasiert und deterministisch (ADR-0004/0008): kein randf(), keine Zeit,
## keine Floats im Zustand, keine Abhaengigkeit von Dictionary-Reihenfolge.

const TICKS_PER_SECOND := 20   ## Sim-Rate (ADR-0015); gilt fuer alle Modi

var tick: int = 0
var run_seed: int = 0
## Nur Darstellung (nicht im Hash/Snapshot): Turm-ids, die diesen Tick gefeuert haben.
var fired: Array[int] = []
## Nur Darstellung: Ereignisse dieses Ticks als Dictionaries {"type": ..., ...}; step() leert sie.
var events: Array[Dictionary] = []

## Spiel aus Regeldaten aufbauen. false (Welt unbrauchbar), wenn die Daten ungueltig sind.
func setup(_p_rules: Dictionary, _p_shop: Dictionary = {}) -> bool:
	push_error("SimBase.setup nicht implementiert")
	return false

## Teilnehmer festlegen (Koop-Roster); Modi ohne Roster ignorieren das.
func set_roster(_ids: Array) -> void:
	pass

## Computergesteuerte Spieler (Lobby-Bots): ids, die das Modell selbst spielt (deterministisch in der Sim). Modi ohne Bots ignorieren das.
func set_bots(_ids: Array) -> void:
	pass

## Stufe der Computerspieler `ids` (Name aus den Regeldaten), nach `set_bots`, vor dem ersten Tick; Modi ohne Stufen ignorieren das.
## false, wenn die Stufe ungueltig ist.
func set_bot_level(_id: int, _level: String) -> bool:
	return true

## Fraktionswahl je Spieler (`facs[i]` zu `ids[i]`, Paket E), vor dem ersten Tick; Modi ohne Fraktionen ignorieren das.
## false, wenn die Wahl ungueltig ist.
func set_factions(_ids: Array, _facs: Array) -> bool:
	return true

## Command fuer seinen Tick vormerken; false bei Vergangenheit/Duplikat.
func submit(_c: Command) -> bool:
	return false

## Pause im Solo: vorgemerkte Commands des aktuellen Ticks sofort ausfuehren, ohne die Spielzeit voranzutreiben
## (kein Tick, Gegner/Timer unveraendert). false = Modus unterstuetzt das nicht (Commands warten auf den naechsten Tick).
func apply_commands_frozen() -> bool:
	return false

## Genau einen Tick ausfuehren.
func step() -> void:
	push_error("SimBase.step nicht implementiert")

func state_hash() -> int:
	return 0

func is_lost() -> bool:
	return false

## Vollstaendiger Zustand fuer Resync (ohne Regeln/Shop, die kommen aus dem Handshake).
func to_dict() -> Dictionary:
	return {}
