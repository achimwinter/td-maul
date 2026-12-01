class_name VoiceBudget
extends RefCounted
## Globales Start-Budget fuer Welt-SFX: hoechstens `max_starts` neue Voices je Zeitfenster (Sekunden), egal welcher Sound.
## Viele Tuerme feuern sonst zig Sounds pro Frame; im Web mischt der Hauptthread (single-threaded) alle Voices im selben
## Takt wie Spiellogik und Musik. Zeit wird uebergeben -> rein testbar (kein Sim-Bezug, nur View/Audio).

var max_starts := 6
var window := 0.1
var _start := -1000.0
var _count := 0

func allow(now: float) -> bool:
	if now - _start >= window:
		_start = now
		_count = 0
	if _count >= max_starts:
		return false
	_count += 1
	return true

func reset() -> void:
	_start = -1000.0
	_count = 0
