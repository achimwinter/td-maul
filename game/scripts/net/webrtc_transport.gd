class_name WebRtcTransport
extends Transport
## WebRTC-Transport (ADR-0003). Pro Gegenstelle eine WebRTCPeerConnection mit einem
## vorab ausgehandelten ("negotiated") DataChannel, zuverlaessig + geordnet. Sterntopologie:
## der Host (ID 1) hat je Client eine Verbindung. Im Web-Export eingebaut; auf Desktop nur mit
## dem webrtc-native-GDExtension -> is_available() prueft das, ohne Fehler zu werfen.
## Verbindungsaufbau ueber ein Signaling (Copy/Paste oder spaeter Relay), ICE nicht-trickle.

signal failed(reason: String)

const ICE_SERVERS := [{"urls": ["stun:stun.l.google.com:19302"]}]
const CHANNEL_ID := 1
const MAX_CLIENTS := 3
const GATHER_QUIET_MS := 1200     ## so lange keine neuen ICE-Kandidaten => fertig
const GATHER_MAX_MS := 6000

class Link:
	extends RefCounted
	var peer_id := 0
	var pc: WebRTCPeerConnection
	var channel: WebRTCDataChannel
	var ice: Array = []            ## lokale Kandidaten [media, index, name]
	var desc_type := ""
	var desc_sdp := ""
	var gathering := false
	var t_start := 0
	var t_last_ice := 0
	var opened := false
	var remote_set := false
	var dead := false

var signaling: Signaling
var _links: Dictionary = {}        ## peer_id -> Link
var _next_slot := 2

## True, wenn WebRTC in dieser Laufzeit nutzbar ist (Web-Export oder webrtc-native).
static func is_available() -> bool:
	if OS.has_feature("web"):
		return true
	if not ClassDB.class_exists("WebRTCPeerConnection"):
		return false
	var pc: WebRTCPeerConnection = WebRTCPeerConnection.new()
	# Ohne webrtc-native liefert Godot nur einen Platzhalter (WebRTCPeerConnectionExtension ohne Implementierung).
	if pc.get_class() == "WebRTCPeerConnectionExtension":
		return false
	var ok: bool = pc.initialize({}) == OK
	if ok:
		pc.close()
	return ok

static func unavailable_message() -> String:
	return "WebRTC ist in dieser Laufzeit nicht verfuegbar (Desktop braucht webrtc-native; im Browser funktioniert es)."

func open_host(p_signaling: Signaling) -> void:
	local_id = HOST_ID
	_set_signaling(p_signaling)

func open_client(p_signaling: Signaling) -> void:
	local_id = 0
	_set_signaling(p_signaling)

## Host: reserviert einen Platz fuer einen weiteren Spieler und erzeugt das Angebot.
## Gibt die Peer-ID des Platzes zurueck (0 bei Fehler). Das Angebot kommt ueber signaling.
## Mit reuse_id > 0 wird ein nicht verbundener (oder toter) Platz neu erzeugt (neuer Code).
## Max. MAX_CLIENTS Plaetze (Architektur bis 4 Spieler, ADR-0014).
func prepare_slot(reuse_id := 0) -> int:
	var id := reuse_id
	if id > 0:
		var old: Link = _links.get(id)
		if old != null:
			if old.opened:
				return 0
			_dispose(old)
	else:
		if _next_slot - 2 >= MAX_CLIENTS:
			return 0
		id = _next_slot
		_next_slot += 1
	var link := _make_link(id)
	if link == null:
		return 0
	link.pc.create_offer()
	return id

func _dispose(l: Link) -> void:
	l.dead = true
	l.channel.close()
	l.pc.close()
	if _links.get(l.peer_id) == l:
		_links.erase(l.peer_id)

func peers() -> Array[int]:
	var out: Array[int] = []
	for id in _links:
		var l: Link = _links[id]
		if l.opened and not l.dead:
			out.append(id)
	return out

func send(peer_id: int, data: PackedByteArray) -> void:
	var l: Link = _links.get(peer_id)
	if l != null and l.opened and not l.dead:
		l.channel.put_packet(data)

func poll() -> void:
	if signaling != null:
		signaling.poll()
	var now := Time.get_ticks_msec()
	for id in _links.keys():
		var l: Link = _links[id]
		if l.dead:
			continue
		l.pc.poll()
		_check_gathering(l, now)
		var st := l.channel.get_ready_state()
		if st == WebRTCDataChannel.STATE_OPEN:
			if not l.opened:
				l.opened = true
				peer_connected.emit(id)
			while l.channel.get_available_packet_count() > 0:
				message.emit(id, l.channel.get_packet())
		elif l.opened and st != WebRTCDataChannel.STATE_CONNECTING:
			_kill(l, "")
			continue
		var cs := l.pc.get_connection_state()
		if cs == WebRTCPeerConnection.STATE_FAILED or cs == WebRTCPeerConnection.STATE_CLOSED:
			_kill(l, tr("Verbindung fehlgeschlagen (Firewall/NAT?)."))

func close() -> void:
	for id in _links.keys():
		var l: Link = _links[id]
		if not l.dead:
			l.channel.close()
			l.pc.close()
			l.dead = true
	_links.clear()
	if signaling != null:
		signaling.close()

# --- intern -------------------------------------------------------------------
func _set_signaling(s: Signaling) -> void:
	signaling = s
	signaling.signal_received.connect(_on_signal)

func _make_link(peer_id: int) -> Link:
	if not is_available():
		failed.emit(unavailable_message())
		return null
	var l := Link.new()
	l.peer_id = peer_id
	l.pc = WebRTCPeerConnection.new()
	if l.pc.initialize({"iceServers": ICE_SERVERS}) != OK:
		failed.emit(unavailable_message())
		return null
	l.channel = l.pc.create_data_channel("lockstep", {"negotiated": true, "id": CHANNEL_ID, "ordered": true})
	if l.channel == null:
		failed.emit(tr("DataChannel konnte nicht erzeugt werden."))
		return null
	l.pc.session_description_created.connect(func(type: String, sdp: String):
		l.pc.set_local_description(type, sdp)
		l.desc_type = type
		l.desc_sdp = sdp
		l.gathering = true
		l.t_start = Time.get_ticks_msec()
		l.t_last_ice = l.t_start)
	l.pc.ice_candidate_created.connect(func(media: String, index: int, cname: String):
		l.ice.append([media, index, cname])
		l.t_last_ice = Time.get_ticks_msec())
	_links[peer_id] = l
	return l

func _check_gathering(l: Link, now: int) -> void:
	if not l.gathering:
		return
	var done := l.pc.get_gathering_state() == WebRTCPeerConnection.GATHERING_STATE_COMPLETE
	if not done and not l.ice.is_empty() and now - l.t_last_ice > GATHER_QUIET_MS:
		done = true
	if not done and now - l.t_start > GATHER_MAX_MS:
		done = true
	if not done:
		return
	l.gathering = false
	var to_id := l.peer_id
	signaling.send_signal(to_id, {
		"from": local_id, "to": to_id, "type": l.desc_type, "sdp": l.desc_sdp, "ice": l.ice})

func _on_signal(from_id: int, msg: Dictionary) -> void:
	match msg["type"]:
		"offer":
			var to_id := int(msg["to"])
			if is_host() or from_id != HOST_ID or to_id < 2 or to_id > MAX_CLIENTS + 1:
				return
			var existing: Link = _links.get(HOST_ID)
			if existing != null:
				if existing.opened:
					return              # bereits verbunden: spaetes/doppeltes Angebot ignorieren
				_dispose(existing)      # erneutes Angebot: alten Link schliessen
			local_id = to_id
			var l := _make_link(HOST_ID)
			if l == null:
				return
			l.remote_set = true
			l.pc.set_remote_description("offer", msg["sdp"])   # erzeugt automatisch die Antwort
			_add_ice(l, msg["ice"])
		"answer":
			var l2: Link = _links.get(from_id)
			if l2 == null or not is_host() or l2.opened or l2.remote_set:
				return                  # doppelte Antwort: ignorieren (neuen Code per prepare_slot(id))
			l2.remote_set = true
			l2.pc.set_remote_description("answer", msg["sdp"])
			_add_ice(l2, msg["ice"])

func _add_ice(l: Link, ice: Array) -> void:
	for c in ice:
		if c is Array and c.size() == 3:
			l.pc.add_ice_candidate(str(c[0]), int(c[1]), str(c[2]))

func _kill(l: Link, reason: String) -> void:
	if l.dead:
		return
	l.dead = true
	var was_open := l.opened
	l.pc.close()
	_links.erase(l.peer_id)
	if was_open:
		peer_disconnected.emit(l.peer_id)
	elif reason != "":
		failed.emit(reason)
