class_name RateLimiter
extends RefCounted
## Mindestabstand pro Schlüssel (z.B. Sound-Name). Zeit wird übergeben (Sekunden) -> rein testbar.

var _last := {}

func allow(key: String, now: float, min_interval: float) -> bool:
	if _last.has(key) and now - _last[key] < min_interval:
		return false
	_last[key] = now
	return true

func reset() -> void:
	_last.clear()
