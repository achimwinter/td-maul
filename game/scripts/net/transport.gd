class_name Transport
extends RefCounted
## Abstrakter Nachrichtenkanal zwischen Peers (ADR-0003). Sterntopologie: der Host hat die
## Peer-ID 1, Clients 2, 3, ... Nachrichten sind Byte-Pakete, zuverlaessig und geordnet
## (WebRTC DataChannel `ordered`). Implementierungen: LoopbackTransport (Tests), WebRtcTransport.
## net/ kennt nur sim/Command und core/ (docs/MODULE.md).

signal peer_connected(peer_id: int)
signal peer_disconnected(peer_id: int)
signal message(peer_id: int, data: PackedByteArray)

const HOST_ID := 1

var local_id := 0   ## 1 = Host; 0 = noch nicht zugewiesen (Client vor dem Angebot)

func is_host() -> bool:
	return local_id == HOST_ID

## Peer-IDs aller aktuell verbundenen Gegenstellen.
func peers() -> Array[int]:
	return []

func send(_peer_id: int, _data: PackedByteArray) -> void:
	pass

func broadcast(data: PackedByteArray) -> void:
	for p in peers():
		send(p, data)

## Pro Frame aufrufen (verarbeitet eingehende Pakete und Verbindungszustaende).
func poll() -> void:
	pass

func close() -> void:
	pass
