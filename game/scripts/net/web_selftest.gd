class_name WebSelfTest
extends Node
## Entwickler-Hook fuer den Browser-Test (nur Web-DEBUG-Export, URL-Parameter ?nettest=host|join):
## fuehrt Handshake + Lockstep ohne UI aus und tauscht die Signaling-Codes ueber
## window.__code (Ausgabe) / window.__remote (Eingabe). Ergebnis in window.__result.
## Ein externer Treiber (z.B. CDP/Playwright) kopiert die Codes zwischen zwei Tabs.

const GOAL := 400

var role := ""
var session: LockstepSession
var _submitted := false
var _started := false
var _bought := false
var _rules: Dictionary
var _shop: Dictionary

static func requested_role() -> String:
	if not OS.has_feature("web") or not OS.has_feature("debug"):
		return ""   # nur in Debug-Exporten (nicht im Produktivbuild)
	var q = JavaScriptBridge.eval("new URLSearchParams(location.search).get('nettest') || ''")
	return str(q)

func start(p_role: String) -> void:
	role = p_role
	if role == "bench":
		_result(Game.current_mode().web_bench())
		return
	var mode := Game.current_mode()
	_rules = mode.load_rules()
	_shop = mode.load_shop()
	var err: String = Net.open(role == "host", _rules, _shop)
	if err != "":
		_result({"error": err})
		return
	session = Net.session
	Net.signaling.code_ready.connect(func(_to: int, code: String):
		JavaScriptBridge.eval("window.__code = '%s'" % code))
	Net.transport.failed.connect(func(t: String): _result({"error": t}))
	session.failed.connect(func(t: String): _result({"error": t}))
	session.started.connect(func(info: Dictionary): session.attach_world(LockstepSession.build_world(info, session.mode)))
	if role == "host":
		Net.transport.prepare_slot()

func _process(_delta: float) -> void:
	if session == null:
		return
	if not _submitted:
		var remote := str(JavaScriptBridge.eval("window.__remote || ''"))
		if remote != "":
			_submitted = true
			var e: String = Net.signaling.submit_code(remote)
			if e != "":
				_result({"error": e})
	if role == "host" and not _started and session.players.size() >= 2:
		_started = true
		session.host_start(7, _rules.duplicate(true), _shop, 4)
	var w := session.world
	if w == null:
		return
	if w.tick >= 10 and not _bought:
		_bought = true
		var c := session.mode.sample_command(session.local_player())
		if c != null:
			session.submit_local(c)
	if w.tick < GOAL:
		session.try_step()
	elif _started or role == "join":
		_started = false
		_result({"tick": w.tick, "hash": str(w.state_hash()), "entities": w.entities.size(),
			"player": session.local_player(), "phase": session.phase})

func _result(d: Dictionary) -> void:
	JavaScriptBridge.eval("window.__result = %s" % JSON.stringify(d))
