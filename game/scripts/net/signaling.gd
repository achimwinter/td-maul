class_name Signaling
extends RefCounted
## Schnittstelle zum Austausch von WebRTC-Verbindungsdaten (ADR-0009). Der WebRtcTransport
## kennt nur diese Klasse. Stufe 1: CopyPasteSignaling (Spieler tauschen Codes manuell).
## Stufe 2 (spaeter): Relay mit Raum-Code (MQTT/Nostr/Worker) als weitere Unterklasse, die
## send_signal ueber das Netz schickt und signal_received bei Eingang feuert.
##
## Signal-Nachricht (Dictionary): {"from": int, "to": int, "type": "offer"|"answer",
## "sdp": String, "ice": [[media, index, name], ...]}  (ICE vollstaendig gesammelt, kein Trickle).

signal signal_received(from_id: int, msg: Dictionary)
## Nur bei manuellen Wegen: ein fertiger Code, den der Nutzer weitergeben muss.
signal code_ready(to_id: int, code: String)

## True, wenn der Mensch Codes kopieren/einfuegen muss (UI zeigt dann Textfelder).
func is_manual() -> bool:
	return false

func send_signal(_to_id: int, _msg: Dictionary) -> void:
	push_error("Signaling.send_signal nicht implementiert")

## Pro Frame aufrufen (fuer Relay-Implementierungen mit Netz-Polling).
func poll() -> void:
	pass

func close() -> void:
	pass
