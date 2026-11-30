class_name LoopbackTransport
extends Transport
## In-Process-Transport fuer Tests (kein Netzwerk). Erzeugt ueber LoopbackHub.

var hub: LoopbackHub
var _peers: Array[int] = []
var _announce: Array[int] = []

func peers() -> Array[int]:
	return _peers.duplicate()

func send(peer_id: int, data: PackedByteArray) -> void:
	if peer_id in _peers:
		hub.enqueue(local_id, peer_id, data.duplicate())

func poll() -> void:
	while not _announce.is_empty():   # peer_connected erst beim naechsten poll (wie echte Transports)
		peer_connected.emit(_announce.pop_front())
	hub.deliver(self)

func close() -> void:
	for p in _peers.duplicate():
		hub.disconnect_pair(local_id, p)

func link(peer_id: int) -> void:
	_peers.append(peer_id)
	_announce.append(peer_id)

func unlink(peer_id: int) -> void:
	if peer_id in _peers:
		_peers.erase(peer_id)
		peer_disconnected.emit(peer_id)
