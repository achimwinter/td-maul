class_name LockstepSession
extends TickSource
## Deterministischer Lockstep mit Input-Delay ueber einen Transport (ADR-0004, ADR-0014).
## Sterntopologie: Host (Spieler 0) relayt Eingaben zwischen Clients (Architektur bis 4 Spieler).
## Ablauf pro Tick t: Eingaben fuer t+delay veroeffentlichen (auch leer), Tick t nur ausfuehren,
## wenn von ALLEN Spielern die Eingaben fuer t vorliegen (sonst warten, nie verwerfen).
## Alle HASH_EVERY Ticks wird der State-Hash mit dem Host verglichen; bei Abweichung bekommt der
## Client einen Snapshot des Hosts (Resync) oder die Sitzung bricht mit Fehlermeldung ab.

signal roster_changed
signal factions_changed                   ## Lobby: Fraktionswahl eines Spielers hat sich geaendert
signal started(info: Dictionary)          ## Start-Handshake abgeschlossen: Welt bauen, attach_world()
signal world_replaced(new_world: SimBase)
signal peer_lost(player_id: int)
signal desync_detected(tick: int, player_id: int)
signal resynced(tick: int)
signal failed(text: String)
signal ended                              ## Game Over erreicht (Endzustand)

enum Phase { LOBBY, STARTING, RUNNING, RESYNC, ENDED, FAILED }

const PROTO := 5                 ## 2: Handshake mit Spielmodus (`mode`, ADR-0019); 3: Fraktionswahl (`faction`/`factions`, ADR-0020); 4: Bot-Stufe (`bot_level` in roster/start, ADR-0025); 5: Hero-Teams/Bots (Teamzuordnung aus Roster+Bots, ADR-0026)
const MAX_PLAYERS := 4
const HASH_EVERY := 20           ## Ticks (= 1 s)
const HISTORY := 200             ## Ticks Eingabe-/Hash-Verlauf (fuer Resync)
const MAX_AHEAD := 600           ## Eingaben weiter in der Zukunft werden verworfen
const MAX_RESYNCS := 3
const CHUNK := 12000
const PING_EVERY_MS := 1000
const MAX_CMDS_PER_FRAME := Wire.MAX_CMDS_PER_FRAME
const MAX_QUEUE := 512           ## lokal wartende Commands; darueber wird abgelehnt (Spam-Schutz)
const MIN_DELAY := 1
const MAX_DELAY := 30
const MAX_SNAP_CHUNKS := 200            ## 200 * 12 KB = 2,4 MB komprimiert
const MAX_SNAP_BYTES := 16 * 1024 * 1024  ## Limit fuer die entpackte Groesse
const SNAP_REQ_COOLDOWN_MS := 3000
const RESYNC_TIMEOUT_MS := 15000
## Erlaubte Nachrichtentypen je Richtung (Whitelist). Alles andere wird verworfen.
const FROM_HOST: Array[String] = ["welcome", "roster", "factions", "reject", "ping", "start", "in", "hash", "lost", "snap", "bye"]
const FROM_CLIENT: Array[String] = ["hello", "pong", "in", "hash", "snap_req", "bye", "faction"]

var transport: Transport
var mode: GameMode               ## Spielmodus (ADR-0019): Pflichtfelder, Datenpruefung, Welt, Commands
var phase := Phase.LOBBY
var players: Array[int] = []     ## verbundene Spieler-IDs (Host = 0)
var lost_players: Array[int] = []
var rules: Dictionary = {}
var shop: Dictionary = {}
var auto_resync := true
var build_id := BuildInfo.id()    ## Build-Kennung fuer den Handshake (Tests duerfen sie ueberschreiben)
var resync_count := 0
var fail_text := ""
var fail_code := ""             ## maschinenlesbarer Grund: "mode", "version", "content", "" (sonst)
var rtt_ms: Dictionary = {}      ## player_id -> letzte gemessene Rundlaufzeit (nur Host)
var bot_level := ""              ## Lobby: Bot-Stufe ("" = Standard der Regeldaten; Host waehlt, Clients spiegeln)
var bot_count := 0               ## Lobby: Anzahl Computerspieler (Host waehlt, Clients spiegeln; nur Modi mit `supports_bots`)
var factions: Dictionary = {}    ## Lobby: player_id -> gewaehlte Fraktions-id (Host autoritativ, Clients spiegeln)

var _local := 0
var _welcomed := false           ## Client: Welcome vom Host erhalten (eigene Spieler-ID bekannt)
var _my_faction := ""            ## eigene Wahl (wird nach dem Welcome an den Host geschickt)
var _lobby_rules: Dictionary = {}  ## Regeldaten des Modus zur Pruefung von Lobby-Nachrichten (vor dem Start)
var _content := 0                ## Content-Hash der lokal geladenen Daten
var _seq := 0
var _queue: Array[Command] = []
var _published := 0              ## naechster noch nicht veroeffentlichter Tick
var _inputs: Dictionary = {}     ## tick -> {player_id -> Array[Command]}
var _my_hash: Dictionary = {}    ## tick -> hash
var _peer_hash: Dictionary = {}  ## tick -> {player_id -> hash} (Host) bzw. {0 -> Hash des Hosts} (Client)
var _stall_start := 0
var _snap_parts: Dictionary = {}
var _snap_id := 0
var _next_ping := 0
var _ping_n := 0
var _snap_req_at: Dictionary = {}   ## peer -> msec der letzten Anforderung (Rate-Limit)
var _resync_since := 0
var rejected_local := 0             ## lokal abgelehnte Commands (Queue voll)
var dropped_messages := 0           ## verworfene/ungueltige Netznachrichten (Diagnose)

func _init(p_transport: Transport, p_content_hash: int, p_mode: GameMode = null) -> void:
	transport = p_transport
	_content = p_content_hash
	mode = p_mode if p_mode != null else ModeRegistry.default_mode()
	transport.peer_connected.connect(_on_peer_connected)
	transport.peer_disconnected.connect(_on_peer_disconnected)
	transport.message.connect(_on_message)
	mode.register_commands()
	if transport.is_host():
		players = [0]
	input_delay = 4

# --- TickSource ---------------------------------------------------------------------
func is_networked() -> bool:
	return true

func local_player() -> int:
	return _local

func is_host() -> bool:
	return transport.is_host()

func is_waiting() -> bool:
	return phase == Phase.RUNNING and _stall_start > 0 and Time.get_ticks_msec() - _stall_start > 700

## Spieler, auf deren Eingaben fuer den aktuellen Tick noch gewartet wird.
func waiting_for() -> Array[int]:
	var out: Array[int] = []
	if world == null:
		return out
	var frame: Dictionary = _inputs.get(world.tick, {})
	for p in players:
		if not frame.has(p):
			out.append(p)
	return out

func is_running() -> bool:
	return phase == Phase.RUNNING or phase == Phase.RESYNC

func submit_local(c: Command) -> void:
	if _queue.size() >= MAX_QUEUE:
		rejected_local += 1
		return
	c.player_id = _local
	c.seq = _seq
	_seq += 1
	_queue.append(c)

func try_step() -> bool:
	if phase != Phase.RUNNING or world == null:
		return false
	if world.is_lost():
		# Game Over ist ein Endzustand: Tick friert ein, keine weiteren Eingaben (ADR-0014).
		phase = Phase.ENDED
		ended.emit()
		return false
	_publish()
	var t := world.tick
	var frame: Dictionary = _inputs.get(t, {})
	for p in players:
		if not frame.has(p):
			if _stall_start == 0:
				_stall_start = Time.get_ticks_msec()
			return false
	_stall_start = 0
	for p in players:
		for c in frame[p]:
			if not world.submit(c):
				_fail(tr("Interner Fehler: verspaeteter oder doppelter Befehl (Tick %d, Spieler %d).") % [t, p])
				return false
	world.step()
	_after_step()
	return true

# --- Lobby / Start -------------------------------------------------------------------
## Host: Spiel starten. delay < 0 => aus gemessener RTT ableiten (mind. 4 Ticks).
func host_start(p_seed: int, p_rules: Dictionary, p_shop: Dictionary, delay: int = -1) -> bool:
	if not is_host() or phase != Phase.LOBBY or players.size() < 1:
		return false
	if players.size() + (bot_count if mode.supports_bots() else 0) < mode.min_participants():
		return false
	var data_err := mode.data_error(p_rules, p_shop)
	if data_err != "":
		_fail(tr("Ungueltige Spieldaten (Start abgebrochen): %s") % data_err)
		return false
	rules = p_rules
	shop = p_shop
	input_delay = delay if delay >= 0 else _auto_delay()
	phase = Phase.STARTING
	var bots := _bot_ids() if mode.supports_bots() else ([] as Array[int])
	var everyone: Array = players.duplicate()
	everyone.append_array(bots)
	everyone.sort()
	var info := {"seed": p_seed, "rules": rules, "shop": shop, "delay": input_delay,
		"players": players.duplicate(), "mode": mode.id, "content": mode.content_hash(rules, shop),
		"factions": mode.resolve_factions(everyone, factions, rules), "bots": bots}
	if mode.supports_bots():
		info["bot_level"] = bot_level if mode.bot_level_valid(rules, bot_level) else mode.bot_level_default(rules)
	_broadcast({"k": "start", "info": info})
	started.emit(info)
	return true

## Baut die Welt aus dem Start-Handshake (Runner/Tests). `null`, wenn die Daten ungueltig sind (#6).
static func build_world(info: Dictionary, p_mode: GameMode = null) -> SimBase:
	var m := p_mode
	if m == null:   # kein stiller Rueckfall auf einen Standardmodus: ohne `mode` im Start-Handshake keine Welt
		var mid = info.get("mode")
		m = ModeRegistry.get_mode(mid) if mid is String else null
	elif info.has("mode") and info["mode"] != m.id:
		return null
	if m == null:
		return null
	var w := m.create_world(info["seed"])
	if not w.setup(info["rules"].duplicate(true), info["shop"]):
		return null
	var bots: Array = info.get("bots", [])
	var everyone: Array = info["players"].duplicate()
	everyone.append_array(bots)
	everyone.sort()
	w.set_roster(everyone)   # Bereit-Abstimmung bzw. Boards: Mitspieler plus Bots
	w.set_bots(bots)
	var lvl = info.get("bot_level", "")
	if lvl is String and lvl != "":
		for b in bots:
			if not w.set_bot_level(b, lvl):
				return null
	var facs = info.get("factions", [])
	if facs is Array and not facs.is_empty() and not w.set_factions(everyone, facs):
		return null   # ungueltige Fraktionswahl (Paket E): keine Welt
	return w

## Nach started(): fertig gebaute Welt uebergeben. Startet den Lockstep.
func attach_world(w: SimBase) -> void:
	world = w
	phase = Phase.RUNNING
	_published = 0
	for i in input_delay:     # Ticks 0..delay-1 sind leer (niemand kann dort Eingaben haben)
		_store_input(_local, i, [])
		_send_input(i, [])
	_published = input_delay

func _auto_delay() -> int:
	var worst := 0
	for p in rtt_ms:
		worst = maxi(worst, rtt_ms[p])
	var ticks := 2 + int(ceil(float(worst) / (1000.0 / SimBase.TICKS_PER_SECOND)))
	return clampi(ticks, 4, 12)

# --- Poll ----------------------------------------------------------------------------
func poll() -> void:
	transport.poll()
	if phase == Phase.RUNNING and world != null and world.is_lost():
		phase = Phase.ENDED     # Game Over: Tick friert ein, keine Eingaben mehr (ADR-0014)
		ended.emit()
	if phase == Phase.RESYNC and Time.get_ticks_msec() - _resync_since > RESYNC_TIMEOUT_MS:
		_fail(tr("Resync-Zeitueberschreitung: Der Host hat keinen Snapshot geliefert."))
		return
	if is_host() and phase == Phase.LOBBY:
		var now := Time.get_ticks_msec()
		if now >= _next_ping:
			_next_ping = now + PING_EVERY_MS
			_ping_n += 1
			_broadcast({"k": "ping", "n": _ping_n, "t": now})

func close() -> void:
	if transport != null:
		_broadcast({"k": "bye", "reason": "closed"})
		transport.close()

# --- Veroeffentlichen / Speichern ------------------------------------------------------
func _publish() -> void:
	var target := world.tick + input_delay
	if _published > target:
		return
	while _published < target:   # nach Resync-Sprung: Luecken mit leeren Eingaben fuellen
		_store_input(_local, _published, [])
		_send_input(_published, [])
		_published += 1
	# Hoechstens MAX_CMDS_PER_FRAME je Tick (der Empfaenger verwirft sonst die ganze Nachricht -> Stall,
	# #141); der Rest bleibt in der Queue und geht in den naechsten Ticks raus (Reihenfolge/seq bleiben).
	# Wegrechnende Commands (Command.field_cost) zaehlen zum Sim-Budget je Spieler/Tick (Command.MAX_HEAVY_PER_TICK):
	# ehrliche Klicks rutschen deshalb in den naechsten Tick (FIFO), statt dort mit "budget" abgelehnt zu werden.
	var n := 0
	var heavy := 0
	while n < mini(_queue.size(), MAX_CMDS_PER_FRAME):
		heavy += _queue[n].field_cost()
		if heavy > Command.MAX_HEAVY_PER_TICK:
			break
		n += 1
	var cmds := _queue.slice(0, n)
	_queue = _queue.slice(n)
	for c in cmds:
		c.tick = target
	# Lokale Commands durch denselben Decoder wie die Empfaenger schicken: was dort verworfen wuerde
	# (ungueltige Nutzdaten, seq), wird auch lokal nicht ausgefuehrt (sonst Desync).
	cmds = Wire.decode_commands(Wire.encode_commands(cmds), _local, target)
	_store_input(_local, target, cmds)
	_send_input(target, cmds)
	_published = target + 1

func _store_input(p: int, t: int, cmds: Array) -> void:
	if not _inputs.has(t):
		_inputs[t] = {}
	if not _inputs[t].has(p):
		_inputs[t][p] = cmds

func _send_input(t: int, cmds: Array) -> void:
	_broadcast({"k": "in", "p": _local, "t": t, "c": Wire.encode_commands(cmds)})

func _broadcast(msg: Dictionary) -> void:
	transport.broadcast(Wire.encode(msg))

func _send_to(peer: int, msg: Dictionary) -> void:
	transport.send(peer, Wire.encode(msg))

# --- Nach jedem Tick ---------------------------------------------------------------------
func _after_step() -> void:
	var t := world.tick
	var old := t - HISTORY
	if t % 50 == 0:
		for k in _inputs.keys():
			if k < old:
				_inputs.erase(k)
		for k in _my_hash.keys():
			if k < old:
				_my_hash.erase(k)
		for k in _peer_hash.keys():
			if k < old:
				_peer_hash.erase(k)
	if t % HASH_EVERY == 0:
		var h := world.state_hash()
		_my_hash[t] = h
		var m := {"k": "hash", "p": _local, "t": t, "h": h}
		if is_host():
			_broadcast(m)
		else:
			_send_to(Transport.HOST_ID, m)
		_check_hash(t)

func _check_hash(t: int) -> void:
	if not _my_hash.has(t) or not _peer_hash.has(t):
		return
	var mine: int = _my_hash[t]
	for p in _peer_hash[t].keys():
		if _peer_hash[t][p] == mine:
			_peer_hash[t].erase(p)
			continue
		_peer_hash[t].erase(p)
		_on_mismatch(t, p)
	if _peer_hash[t].is_empty():
		_peer_hash.erase(t)

func _on_mismatch(t: int, p: int) -> void:
	desync_detected.emit(t, p)
	if auto_resync and resync_count >= MAX_RESYNCS:
		_fail(tr("Wiederholter Desync (Tick %d) trotz %d Resyncs. Vermutlich unterschiedliche Spielversion oder Plattform; bitte neu laden und neu starten.") % [t, resync_count])
		return
	if not auto_resync:
		_fail(tr("Desync: Spielzustand weicht ab (Tick %d). Die Sitzung wurde beendet; bitte neu starten.") % t)
		return
	if not is_host():
		resync_count += 1
		phase = Phase.RESYNC
		_resync_since = Time.get_ticks_msec()
		_send_to(Transport.HOST_ID, {"k": "snap_req", "t": t})
	# Host: wartet auf die Snapshot-Anforderung des betroffenen Clients.

# --- Eingehende Nachrichten ------------------------------------------------------------------
func _on_peer_connected(peer: int) -> void:
	if not is_host() and peer == Transport.HOST_ID:
		_send_to(peer, {"k": "hello", "v": PROTO, "mode": mode.id, "content": _content, "build": build_id})

func _on_peer_disconnected(peer: int) -> void:
	var p := peer - 1
	if not is_host() and peer == Transport.HOST_ID:
		p = 0
	if p in lost_players or phase == Phase.FAILED or phase == Phase.ENDED:
		return
	if phase == Phase.LOBBY:
		players.erase(p)
		factions.erase(p)
		roster_changed.emit()
		if is_host():
			_broadcast({"k": "roster", "players": players, "bots": bot_count, "bot_level": bot_level})
			_broadcast_factions()
		return
	lost_players.append(p)   # bleibt in players: ohne seine Eingaben stallt der Lockstep (Pause)
	if is_host():
		_broadcast({"k": "lost", "p": p})
	peer_lost.emit(p)

func _on_message(peer: int, data: PackedByteArray) -> void:
	var m := Wire.decode(data)
	if m.is_empty() or phase == Phase.FAILED:
		return
	# Richtung pruefen: Der Host empfaengt nur Client-Nachrichten, Clients nur Host-Nachrichten.
	var allowed: Array[String] = FROM_CLIENT if is_host() else FROM_HOST
	if not (m["k"] in allowed) or (not is_host() and peer != Transport.HOST_ID):
		dropped_messages += 1
		return
	match m["k"]:
		"hello": _on_hello(peer, m)
		"welcome":
			if not _same(m.get("mode"), mode.id):
				_fail_with("mode", tr("Anderer Spielmodus als der Host."))
			elif m.get("p") is int and _valid_roster(m.get("players")):
				_local = m["p"]
				_welcomed = true
				_set_roster(m["players"])
				if _my_faction != "":
					_send_to(Transport.HOST_ID, {"k": "faction", "f": _my_faction})
		"roster":
			if _valid_roster(m.get("players")):
				if m.get("bots") is int and m["bots"] >= 0 and m["bots"] + m["players"].size() <= MAX_PLAYERS:
					bot_count = m["bots"]
				if m.get("bot_level") is String and m["bot_level"].length() <= 32:
					bot_level = m["bot_level"]
				_set_roster(m["players"])
		"factions": _on_factions(m)
		"faction": _on_faction(peer, m)
		"reject":
			fail_code = str(m.get("why", ""))
			_fail(str(m.get("reason", tr("Beitritt abgelehnt."))).left(300))
		"ping": _send_to(peer, {"k": "pong", "n": m.get("n", 0), "t": m.get("t", 0)})
		"pong":
			if is_host() and m.get("t") is int:
				rtt_ms[peer - 1] = maxi(0, Time.get_ticks_msec() - int(m["t"]))
		"start": _on_start(m)
		"in": _on_input(peer, m)
		"hash": _on_hash(peer, m)
		"lost":
			if not is_host() and m.get("p") is int and not (m["p"] in lost_players):
				lost_players.append(m["p"])
				peer_lost.emit(m["p"])
		"snap_req": _on_snap_req(peer)
		"snap": _on_snap_chunk(m)
		"bye":
			if peer == Transport.HOST_ID and not is_host() and m.get("text") is String:
				_fail(String(m["text"]).left(300))

func _on_hello(peer: int, m: Dictionary) -> void:
	if not is_host():
		return
	if not _same(m.get("v"), PROTO):
		_send_to(peer, {"k": "reject", "why": "version", "reason": tr("Unterschiedliche Spielversion (Protokoll). Bitte beide Seiten neu laden.")})
		return
	# Modus zuerst: Peers in verschiedenen Spielmodi tauschen nie Daten aus (ADR-0019).
	if not _same(m.get("mode"), mode.id):
		_send_to(peer, {"k": "reject", "why": "mode", "reason": tr("Anderer Spielmodus (Host: %s, Du: %s). Beide Seiten muessen denselben Modus waehlen.") % [mode.id, _mode_label(m.get("mode"))]})
		return
	if not _same(m.get("build"), build_id):
		_send_to(peer, {"k": "reject", "why": "version", "reason": tr("Unterschiedliche Spielversion (Host: %s, Du: %s). Bitte beide Seiten neu laden.") % [build_id, str(m.get("build", "?"))]})
		return
	if not _same(m.get("content"), _content):
		_send_to(peer, {"k": "reject", "why": "content", "reason": tr("Unterschiedliche Spielversion oder Daten. Beide Seiten brauchen denselben Stand.")})
		return
	if phase != Phase.LOBBY or players.size() + bot_count >= MAX_PLAYERS:
		_send_to(peer, {"k": "reject", "why": "full", "reason": tr("Das Spiel laeuft bereits oder ist voll.")})
		return
	var p := peer - 1
	if not (p in players):
		players.append(p)
		players.sort()
	_send_to(peer, {"k": "welcome", "p": p, "mode": mode.id, "players": players})
	_broadcast({"k": "roster", "players": players, "bots": bot_count, "bot_level": bot_level})
	_broadcast_factions()
	roster_changed.emit()

# --- Bots (Lobby, ADR-0025) -----------------------------------------------------------------
## Host: Anzahl Computerspieler setzen (0..freie Plaetze); nur in der Lobby und nur in Modi mit Bots. Gibt die gesetzte Anzahl zurueck.
func set_bot_count(n: int) -> int:
	if not is_host() or phase != Phase.LOBBY or not mode.supports_bots():
		return bot_count
	bot_count = clampi(n, 0, MAX_PLAYERS - players.size())
	_broadcast({"k": "roster", "players": players, "bots": bot_count, "bot_level": bot_level})
	roster_changed.emit()
	return bot_count

## Host: Bot-Stufe waehlen (nur Lobby, nur Modi mit Stufen); ungueltige Namen werden ignoriert. Gibt die gesetzte Stufe zurueck.
func set_bot_level(level: String) -> String:
	if not is_host() or phase != Phase.LOBBY or not mode.supports_bots() or not mode.bot_level_valid(_rules_for_factions(), level):
		return bot_level
	bot_level = level
	_broadcast({"k": "roster", "players": players, "bots": bot_count, "bot_level": bot_level})
	roster_changed.emit()
	return bot_level

## Spieler-ids der Bots: die ersten freien Plaetze 0..3 (nach den Mitspielern), deterministisch.
func _bot_ids() -> Array[int]:
	var out: Array[int] = []
	for p in MAX_PLAYERS:
		if out.size() >= bot_count:
			break
		if not (p in players):
			out.append(p)
	return out

# --- Fraktionswahl (Lobby, ADR-0020) -------------------------------------------------------
## Regeldaten fuer die Pruefung von Fraktions-Ids vor dem Start: die der laufenden Sitzung, sonst die lokalen des Modus.
func _rules_for_factions() -> Dictionary:
	if not rules.is_empty():
		return rules
	if _lobby_rules.is_empty():
		_lobby_rules = mode.load_rules()
	return _lobby_rules

func faction_valid(f: Variant) -> bool:
	return f is String and mode.faction_valid(_rules_for_factions(), f)

## Eigene Fraktion waehlen (Lobby). false bei unbekannter Fraktion oder wenn das Spiel schon laeuft.
## Host: gilt sofort und wird an alle verteilt; Client: wird dem Host gemeldet (nach dem Welcome).
func set_faction(f: String) -> bool:
	if phase != Phase.LOBBY or not faction_valid(f):
		return false
	_my_faction = f
	if is_host():
		factions[_local] = f
		_broadcast_factions()
		factions_changed.emit()
	elif _welcomed:
		_send_to(Transport.HOST_ID, {"k": "faction", "f": f})
	return true

func _on_faction(peer: int, m: Dictionary) -> void:
	if not is_host():
		return
	var p := peer - 1
	if phase != Phase.LOBBY or not (p in players) or not faction_valid(m.get("f")):
		dropped_messages += 1
		return
	factions[p] = m["f"]
	_broadcast_factions()
	factions_changed.emit()

func _broadcast_factions() -> void:
	var pairs := []
	for p in players:
		if factions.has(p):
			pairs.append([p, factions[p]])
	_broadcast({"k": "factions", "f": pairs})

func _on_factions(m: Dictionary) -> void:
	if is_host() or phase != Phase.LOBBY or not (m.get("f") is Array) or m["f"].size() > MAX_PLAYERS:
		return
	var out := {}
	for pr in m["f"]:
		if not (pr is Array and pr.size() == 2 and pr[0] is int and pr[0] >= 0 and pr[0] < MAX_PLAYERS and faction_valid(pr[1])):
			dropped_messages += 1
			return   # ganze Nachricht verwerfen
		out[pr[0]] = pr[1]
	factions = out
	factions_changed.emit()

func _set_roster(arr: Array) -> void:
	players.clear()
	for p in arr:
		players.append(int(p))
	roster_changed.emit()

func _on_start(m: Dictionary) -> void:
	if is_host() or phase != Phase.LOBBY or not (m.get("info") is Dictionary):
		return
	var info: Dictionary = m["info"]
	if not _same(info.get("mode"), mode.id):
		_fail_with("mode", tr("Anderer Spielmodus als der Host."))
		return
	if not _valid_start(info):
		_fail(tr("Ungueltiger Start (Protokollfehler)."))
		return
	if mode.content_hash(info["rules"], info["shop"]) != info["content"]:
		_fail(tr("Regeldaten des Hosts sind beschaedigt (Hash)."))
		return
	var start_err := mode.start_info_error(info)
	if start_err != "":
		_fail(tr("Ungueltiger Start (Protokollfehler)."))
		push_warning("Start abgelehnt: " + start_err)
		return
	# Der Client prueft gegen SEINE Daten, nicht nur gegen die Selbstauskunft des Hosts (#143).
	if info["content"] != _content:
		_fail(tr("Unterschiedliche Spielversion oder Daten. Beide Seiten brauchen denselben Stand."))
		return
	var data_err := mode.data_error(info["rules"], info["shop"])
	if data_err != "":
		_fail(tr("Ungueltige Spieldaten des Hosts: %s") % data_err)
		return
	rules = info["rules"]
	shop = info["shop"]
	input_delay = info["delay"]
	_set_roster(info["players"])
	phase = Phase.STARTING
	started.emit(info)

static func _valid_roster(arr: Variant) -> bool:
	if not (arr is Array) or arr.size() > MAX_PLAYERS:
		return false
	for p in arr:
		if not (p is int and p >= 0 and p < MAX_PLAYERS):
			return false
	return true

func _valid_start(info: Dictionary) -> bool:
	if not (info.get("seed") is int and info.get("delay") is int and info.get("content") is int):
		return false
	if info["delay"] < MIN_DELAY or info["delay"] > MAX_DELAY:
		return false
	if not (info.get("rules") is Dictionary and info.get("shop") is Dictionary):
		return false
	if not _valid_roster(info.get("players")) or info["players"].is_empty():
		return false
	for key in mode.rules_required_keys():
		if not info["rules"].has(key):
			return false
	var bots = info.get("bots", [])   # optional (Modi ohne Bots): ids ausserhalb der Mitspieler, zusammen hoechstens MAX_PLAYERS
	if not (bots is Array and bots.size() + info["players"].size() <= MAX_PLAYERS and (bots.is_empty() or mode.supports_bots())):
		return false
	for b in bots:
		if not (b is int and b >= 0 and b < MAX_PLAYERS and not (b in info["players"]) and bots.count(b) == 1):
			return false
	return true

func _on_input(peer: int, m: Dictionary) -> void:
	if not (m.get("t") is int and m.get("p") is int):
		return
	var t: int = m["t"]
	var p: int = m["p"]
	if is_host():
		p = peer - 1               # Herkunft nie dem Absender glauben
	elif peer != Transport.HOST_ID:
		return
	if p == _local or not (p in players) or t < 0:
		return
	var floor_tick := world.tick if world != null else 0
	if t > floor_tick + MAX_AHEAD or (world != null and t < floor_tick - HISTORY):
		return
	var raw_cmds = m.get("c")
	if raw_cmds is Array and raw_cmds.size() > MAX_CMDS_PER_FRAME:
		dropped_messages += 1
		return
	var cmds := Wire.decode_commands(raw_cmds, p, t)
	_store_input(p, t, cmds)
	if is_host():
		for other in transport.peers():
			if other != peer:
				_send_to(other, {"k": "in", "p": p, "t": t, "c": Wire.encode_commands(cmds)})

func _on_hash(peer: int, m: Dictionary) -> void:
	if not (m.get("t") is int and m.get("h") is int):
		return
	var t: int = m["t"]
	var src := peer - 1 if is_host() else 0
	if is_host() and not (src in players):
		return
	var floor_tick := world.tick if world != null else 0
	if t < floor_tick - HISTORY or t > floor_tick + MAX_AHEAD or t % HASH_EVERY != 0:
		dropped_messages += 1
		return
	if not _peer_hash.has(t):
		_peer_hash[t] = {}
	_peer_hash[t][src] = m["h"]
	_check_hash(t)

# --- Resync ------------------------------------------------------------------------------------
func _on_snap_req(peer: int) -> void:
	if not is_host() or world == null:
		return
	var now := Time.get_ticks_msec()
	if now - _snap_req_at.get(peer, -SNAP_REQ_COOLDOWN_MS) < SNAP_REQ_COOLDOWN_MS:
		dropped_messages += 1
		return
	_snap_req_at[peer] = now
	var plain := var_to_bytes(world.to_dict())
	var size := plain.size()
	var raw := plain.compress(FileAccess.COMPRESSION_DEFLATE)
	_snap_id += 1
	var n := int(ceil(float(raw.size()) / CHUNK))
	for i in n:
		_send_to(peer, {"k": "snap", "id": _snap_id, "i": i, "n": n, "size": size,
			"tick": world.tick, "h": world.state_hash(), "d": raw.slice(i * CHUNK, (i + 1) * CHUNK)})

func _on_snap_chunk(m: Dictionary) -> void:
	if is_host() or phase != Phase.RESYNC:
		return
	if not (m.get("id") is int and m.get("i") is int and m.get("n") is int and m.get("d") is PackedByteArray
			and m.get("size") is int and m.get("tick") is int and m.get("h") is int):
		return
	if m["n"] < 1 or m["n"] > MAX_SNAP_CHUNKS or m["i"] < 0 or m["i"] >= m["n"] \
			or m["d"].size() > CHUNK or m["size"] < 1 or m["size"] > MAX_SNAP_BYTES:
		_fail(tr("Resync fehlgeschlagen: ungueltige Snapshot-Daten."))
		return
	var parts: Dictionary = _snap_parts.get(m["id"], {})
	parts[m["i"]] = m["d"]
	_snap_parts = {m["id"]: parts}
	if parts.size() < m["n"]:
		return
	var raw := PackedByteArray()
	for i in m["n"]:
		raw.append_array(parts[i])
	_snap_parts.clear()
	var plain := raw.decompress(m["size"], FileAccess.COMPRESSION_DEFLATE)
	var d = bytes_to_var(plain) if plain.size() == m["size"] else null
	if not d is Dictionary:
		_fail(tr("Resync fehlgeschlagen: Snapshot ungueltig."))
		return
	var w := mode.world_from_dict(d, rules.duplicate(true), shop)
	if w == null:
		_fail(tr("Resync fehlgeschlagen: Snapshot ungueltig."))
		return
	if w.state_hash() != m["h"] or w.tick != m["tick"]:
		_fail(tr("Resync fehlgeschlagen: Snapshot passt nicht zum Hash des Hosts."))
		return
	world = w
	_my_hash.clear()
	_peer_hash.clear()
	_stall_start = 0
	phase = Phase.RUNNING
	world_replaced.emit(w)
	resynced.emit(w.tick)

## Typsicherer Vergleich: Fremdwerte (int vs String) duerfen keinen Skriptfehler ausloesen.
static func _same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b

static func _mode_label(v: Variant) -> String:
	return str(v).left(32) if v is String else "?"

func _fail_with(code: String, text: String) -> void:
	if phase != Phase.FAILED:
		fail_code = code
	_fail(text)

func _fail(text: String) -> void:
	if phase == Phase.FAILED:
		return
	fail_text = text
	phase = Phase.FAILED
	if is_host():
		_broadcast({"k": "bye", "reason": "failed", "text": text})
	failed.emit(text)
