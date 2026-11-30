class_name LoopbackTransport
extends Transport
## In-Process-Transport fuer Tests (kein Netzwerk). Erzeugt ueber LoopbackHub.

var hub: LoopbackHub
var _peers: Array[int] = []

func peers() -> Array[int]:
	return _peers.duplicate()

func send(peer_id: int, data: PackedByteArray) -> void:
	if peer_id in _peers:
		hub.enqueue(local_id, peer_id, data.duplicate())

func poll() -> void:
	hub.deliver(self)

func close() -> void:
	for p in _peers.duplicate():
		hub.disconnect_pair(local_id, p)

func link(peer_id: int) -> void:
	_peers.append(peer_id)
	peer_connected.emit(peer_id)

func unlink(peer_id: int) -> void:
	if peer_id in _peers:
		_peers.erase(peer_id)
		peer_disconnected.emit(peer_id)
