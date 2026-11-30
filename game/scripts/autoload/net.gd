extends Node
## Koop-Netzwerk. Statisches Hosting => kein eigener Server.
## Ansatz: WebRTC (P2P). Host ist autoritativ, Client sendet nur Eingaben.
## Signaling siehe docs/ARCHITEKTUR.md (Start: Copy/Paste-Codes, später Relay).

signal peer_joined(id: int)
signal peer_left(id: int)

var is_host := false
var peer: WebRTCMultiplayerPeer

func host_game() -> void:
	is_host = true
	peer = WebRTCMultiplayerPeer.new()
	peer.create_server()
	multiplayer.multiplayer_peer = peer

func join_game() -> void:
	is_host = false
	peer = WebRTCMultiplayerPeer.new()
	peer.create_client(randi_range(2, 1 << 30))
	multiplayer.multiplayer_peer = peer
