class_name LoopbackHub
extends RefCounted
## Verbindet LoopbackTransports im selben Prozess. Pakete werden wie auf dem Draht kopiert,
## Latenz zaehlt in step()-Schritten (deterministisch, kein Echtzeit-Bezug).
## Nutzung: hub := LoopbackHub.new(); host := hub.create_host(); c := hub.create_client();
## dann pro Schritt hub.step() und die Transports/Sessions pollen.

var latency := 1             ## Schritte bis zur Zustellung
var jitter := 0              ## zusaetzliche 0..jitter Schritte (deterministisch geseedet)
var keep_order := true       ## false: Jitter darf Pakete umordnen (nur Robustheitstests)
var now := 0
var _rng := RandomNumberGenerator.new()
var _ts: Dictionary = {}     ## id -> LoopbackTransport
var _queue: Array = []       ## {from, to, at, data, n}
var _n := 0
var _last_at: Dictionary = {}

func _init(p_seed: int = 1) -> void:
	_rng.seed = p_seed

func create_host() -> LoopbackTransport:
	var t := LoopbackTransport.new()
	t.hub = self
	t.local_id = Transport.HOST_ID
	_ts[t.local_id] = t
	return t

## Neuer Client; sofort mit dem Host verbunden (peer_connected feuert beim naechsten poll()).
func create_client() -> LoopbackTransport:
	var t := LoopbackTransport.new()
	t.hub = self
	t.local_id = _ts.size() + 1
	_ts[t.local_id] = t
	var host: LoopbackTransport = _ts[Transport.HOST_ID]
	host.link(t.local_id)
	t.link(Transport.HOST_ID)
	return t

func step() -> void:
	now += 1

func disconnect_pair(a: int, b: int) -> void:
	_queue = _queue.filter(func(m): return not ((m.from == a and m.to == b) or (m.from == b and m.to == a)))
	if _ts.has(a):
		_ts[a].unlink(b)
	if _ts.has(b):
		_ts[b].unlink(a)

func enqueue(from: int, to: int, data: PackedByteArray) -> void:
	var at := now + latency
	if jitter > 0:
		at += _rng.randi_range(0, jitter)
	var key := "%d>%d" % [from, to]
	if keep_order:
		at = maxi(at, _last_at.get(key, 0))
	_last_at[key] = at
	_n += 1
	_queue.append({"from": from, "to": to, "at": at, "data": data, "n": _n})

func deliver(t: LoopbackTransport) -> void:
	var due := _queue.filter(func(m): return m.to == t.local_id and m.at <= now)
	if due.is_empty():
		return
	due.sort_custom(func(a, b): return a.at < b.at or (a.at == b.at and a.n < b.n))
	for m in due:
		_queue.erase(m)
		t.message.emit(m.from, m.data)
