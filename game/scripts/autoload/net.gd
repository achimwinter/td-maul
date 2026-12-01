extends Node
## Haelt die aktuelle Koop-Sitzung (Transport, Signaling, LockstepSession) ueber Szenen hinweg und
## pollt sie jeden Frame. Logik liegt in net/ (ADR-0014); hier nur Verdrahtung.

var session: LockstepSession
var transport: WebRtcTransport
var signaling: CopyPasteSignaling

func _process(_delta: float) -> void:
	if session != null:
		session.poll()

func in_coop() -> bool:
	return session != null

## Sitzung vorbereiten (Host oder Client). Gibt "" bei Erfolg oder eine Fehlermeldung zurueck.
func open(as_host: bool, p_rules: Dictionary, p_shop: Dictionary) -> String:
	shutdown()
	if not WebRtcTransport.is_available():
		return WebRtcTransport.unavailable_message()
	signaling = CopyPasteSignaling.new()
	signaling.mode_id = Game.current_mode().id
	transport = WebRtcTransport.new()
	if as_host:
		transport.open_host(signaling)
	else:
		transport.open_client(signaling)
	var mode := Game.current_mode()
	session = LockstepSession.new(transport, mode.content_hash(p_rules, p_shop), mode)
	return ""

func shutdown() -> void:
	if session != null:
		session.close()
	session = null
	transport = null
	signaling = null
