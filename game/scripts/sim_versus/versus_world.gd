class_name VersusWorld
extends SimBase
## Versus (ADR-0025, CORE_IDEA_VERSUS.md): jeder gegen jeden. Je Spieler ein eigenes Maul-Board (`SimWorld` mit Roster [p],
## gleiche Karte/Seed), gemeinsame Wellenuhr: Ist die aktuelle Welle bei dem ersten Spieler erledigt, startet nach
## `versus.next_wave_ticks` die naechste Welle bei ALLEN (Wellen stapeln sich bei Zurueckliegenden). Ohne Erledigung startet
## sie spaetestens nach `versus.cap_ticks`. Ausgeschiedene (0 Leben) frieren ein. Commands gehen an das Board ihres Spielers.
## Deterministisch wie die Maul-Sim: nur Ganzzahlen, feste Reihenfolge (Boards nach Spieler-id).

const PHASE_INITIAL := 0     ## Anlaufzeit bis zur ersten Welle
const PHASE_RUNNING := 1     ## Welle laeuft, noch kein Spieler fertig
const PHASE_COUNTDOWN := 2   ## ein Spieler war fertig, kurzer Timer bis zur naechsten Welle
const PHASE_END := 3         ## alle Wellen gestartet

var rules: Dictionary = {}
var shop_defs: Dictionary = {}
var boards: Array[SimWorld] = []   ## je Spieler, aufsteigend nach Spieler-id
var players: Array[int] = []       ## Spieler-id je Board (gleicher Index)
var wave_global := 0               ## bereits gestartete Wellen
var clock_phase := PHASE_INITIAL
var clock_timer := 0               ## Ticks bis zum Start der naechsten Welle (INITIAL/COUNTDOWN)
var since_wave := 0                ## Ticks seit dem letzten Wellenstart (Obergrenze)
var eliminated: Array[int] = []    ## Spieler-ids in der Reihenfolge des Ausscheidens
var data_err := ""
var bots: Array[int] = []          ## computergesteuerte Spieler (aufsteigend, Teilmenge von `players`)
var view_player := -1              ## nur Darstellung (nicht im Hash): dessen Board liefert `fired`/Events fuer die Ansicht
const BOT_EVERY := TdBot.DECISION_EVERY
const BOT_LEVEL_KEYS := ["decide_every", "row_gap", "first_row", "gap_width", "towers_base", "towers_min", "stone_share_permille"]
var _bots: Dictionary = {}         ## Spieler-id -> TdBot
var _levels: Dictionary = {}       ## Spieler-id -> Bot-Stufe (nur wenn von `rules.versus.bot_level` abweichend)
var _initial_count := 0
var _relic_wave: Dictionary = {}   ## Spieler-id -> letzte Welle, fuer die das Board sein Relikt-Angebot geprueft hat (im Hash/Snapshot)

func _init(p_seed: int = 0) -> void:
	run_seed = p_seed
	CommandCatalog.register_all()

## Regeln des Modus: Maul-Regeln plus Overlay (`data/versus/rules.json`). Relikte bleiben je Board (V4: je Spieler eigenes Angebot nach jeder `relics.every`-ten Welle).
static func make_rules(base: Dictionary, overlay: Dictionary) -> Dictionary:
	var r: Dictionary = base.duplicate(true)
	for k in overlay:
		if k in ["id", "overlay_of"]:
			continue
		if overlay[k] is Dictionary and r.get(k) is Dictionary:
			for kk in overlay[k]:
				r[k][kk] = overlay[k][kk]
		else:
			r[k] = overlay[k]
	r["wave"]["external_start"] = true
	return r

static func data_error(p_rules: Dictionary, p_shop: Dictionary) -> String:
	var v = p_rules.get("versus")
	if not v is Dictionary:
		return "rules.versus fehlt"
	for k in ["first_wave_ticks", "next_wave_ticks", "cap_ticks"]:
		if not (v.get(k) is int and v[k] >= 1 and v[k] <= 1 << 24):
			return "rules.versus.%s fehlt/ungueltig" % k
	if v["cap_ticks"] < v["next_wave_ticks"]:
		return "rules.versus.cap_ticks < next_wave_ticks"
	if not (p_rules.get("wave") is Dictionary and p_rules["wave"].get("external_start") == true):
		return "rules.wave.external_start fehlt"
	var lv = v.get("bot_levels")
	if not (lv is Dictionary and not lv.is_empty() and v.get("bot_level") is String and lv.has(v["bot_level"])):
		return "rules.versus.bot_levels/bot_level fehlt/ungueltig"
	for lname in lv:
		if not lv[lname] is Dictionary:
			return "rules.versus.bot_levels.%s ungueltig" % lname
		for k in lv[lname]:
			if not (k in BOT_LEVEL_KEYS and lv[lname][k] is int and lv[lname][k] >= 1 and lv[lname][k] <= 1000):
				return "rules.versus.bot_levels.%s.%s ungueltig" % [lname, k]
	if int(p_rules.get("players", 0)) > 4:
		return "rules.players > 4 (Versus: bis 4 Spieler)"
	return SimWorld.data_error(p_rules, p_shop)

## false, wenn die Daten ungueltig sind (Grund in `data_err`).
func setup(p_rules: Dictionary, p_shop: Dictionary = {}) -> bool:
	data_err = data_error(p_rules, p_shop)
	if data_err != "":
		push_error("Ungueltige Versus-Daten: " + data_err)
		return false
	rules = p_rules
	shop_defs = p_shop
	boards.clear()
	players.clear()
	for p in int(rules["players"]):
		var b := SimWorld.new(run_seed)   # gleicher Seed => gleiche Karte fuer alle
		if not b.setup(rules, shop_defs):
			data_err = b.data_err
			return false
		b.set_roster([p])
		boards.append(b)
		players.append(p)
	_initial_count = boards.size()
	clock_phase = PHASE_INITIAL
	clock_timer = int(rules["versus"]["first_wave_ticks"])
	return true

## Teilnehmer festlegen (vor Tick 0): nur diese Spieler bekommen ein Board.
func set_roster(ids: Array) -> void:
	if tick != 0:
		return
	var keep: Array[int] = []
	for p in ids:
		if p is int and players.has(p) and not keep.has(p):
			keep.append(p)
	if keep.is_empty():
		return
	keep.sort()
	var nb: Array[SimWorld] = []
	for p in keep:
		nb.append(boards[players.find(p)])
	boards = nb
	players = keep
	_initial_count = boards.size()

## Bots festlegen (vor Tick 0, muessen im Roster sein); jeder spielt "maze" auf seinem Board.
func set_bots(ids: Array) -> void:
	if tick != 0:
		return
	bots.clear()
	_bots.clear()
	_levels.clear()
	for p in ids:
		if p is int and players.has(p) and not bots.has(p):
			bots.append(p)
	bots.sort()
	for p in bots:
		_make_bot(p)

func _make_bot(p: int) -> void:
	_bots[p] = TdBot.new(board_of(p), "maze", run_seed * 31 + p, bot_overrides(p))

## Bot waehlt ein offenes Relikt deterministisch: Wirkung gold > damage > range > lives, dann hoeherer Wert, dann kleinerer Index.
func _bot_pick_relic(p: int) -> void:
	var b := board_of(p)
	if b.relic_offer.is_empty():
		return
	const PRIO := {"gold": 3, "damage": 2, "range": 1, "lives": 0}
	var best := -1
	var best_key := -1
	for i in b.relic_offer.size():
		var d := b.relic_def(b.relic_offer[i])
		var key: int = int(PRIO.get(d.get("effect", ""), 0)) * 100000 + int(d.get("value", 0))
		if key > best_key:
			best_key = key
			best = i
	if best >= 0:
		b.try_pick_relic(p, best)

## Stufe des Bots `p`: eigene Einstellung oder `rules.versus.bot_level` (Daten, im Content-Hash).
func bot_level_of(p: int) -> String:
	return _levels.get(p, rules["versus"]["bot_level"])

## Stufe eines Bots festlegen (vor Tick 0, Bot muss existieren, Stufe muss in `rules.versus.bot_levels` stehen).
func set_bot_level(p: int, level: String) -> bool:
	if tick != 0 or not bots.has(p) or not rules["versus"]["bot_levels"].has(level):
		return false
	_levels[p] = level
	_make_bot(p)
	return true

## Strategie-Werte der Stufe des Bots `p` (ohne `decide_every`).
func bot_overrides(p: int) -> Dictionary:
	var o: Dictionary = (rules["versus"]["bot_levels"][bot_level_of(p)] as Dictionary).duplicate()
	o.erase("decide_every")
	return o

## Ticks zwischen zwei Entscheidungsrunden des Bots `p` (Stufe).
func bot_every(p: int) -> int:
	return int(rules["versus"]["bot_levels"][bot_level_of(p)].get("decide_every", BOT_EVERY))

func is_bot(player: int) -> bool:
	return bots.has(player)

func set_factions(ids: Array, facs: Array) -> bool:
	if tick != 0 or ids.size() != facs.size():
		return false
	for p in ids:
		if not (p is int and players.has(p)):
			return false
	for i in ids.size():
		if not boards[players.find(ids[i])].set_factions([ids[i]], [facs[i]]):
			return false
	return true

func board_of(player: int) -> SimWorld:
	var i := players.find(player)
	return boards[i] if i >= 0 else null

func is_eliminated(player: int) -> bool:
	return eliminated.has(player)

## Commands gehen an das Board ihres Spielers; unbekannte Spieler werden abgelehnt.
func submit(c: Command) -> bool:
	var b := board_of(c.player_id)
	return b != null and b.submit(c)

func is_lost() -> bool:
	return false

func alive_count() -> int:
	var n := 0
	for b in boards:
		if not b.is_lost():
			n += 1
	return n

## Ende: alle Boards fertig (verloren oder alle Wellen geschafft) oder, bei mindestens zwei Startern, nur noch einer uebrig.
func is_over() -> bool:
	if _initial_count >= 2 and alive_count() <= 1:
		return true
	for b in boards:
		if not b.is_over():
			return false
	return true

func step() -> void:
	if is_over():
		return
	events.clear()
	fired.clear()
	_tick_clock()
	for p in bots:
		if tick % bot_every(p) == 0:
			if not board_of(p).is_over():
				_bot_pick_relic(p)
				_bots[p].decide_player(p)
	for i in boards.size():
		var b := boards[i]
		b.step()
		_check_relic_offer(players[i], b)
		if players[i] == view_player:
			fired = b.fired.duplicate()
		for ev in b.events:
			var e: Dictionary = ev.duplicate()
			e["board"] = players[i]
			events.append(e)
	for i in boards.size():   # Ausscheiden nach dem Schritt, Reihenfolge nach Spieler-id
		if boards[i].is_lost() and not eliminated.has(players[i]):
			eliminated.append(players[i])
			events.append({"type": "player_eliminated", "player": players[i], "board": players[i]})
	tick += 1

func run(ticks: int) -> void:
	for i in ticks:
		step()

## Extern gesteuerte Boards kennen keinen "Welle erledigt"-Schritt im Direktor: Ist das Board nach Welle n leer (nichts mehr
## zu spawnen, keine Gegner), bietet es einmal je Welle Relikte an (Maul-Regel `relics.every`, eigener Stream je Board).
func _check_relic_offer(p: int, b: SimWorld) -> void:
	var w := b.director.wave
	if w <= int(_relic_wave.get(p, 0)) or b.is_over() or not _board_idle(b):
		return
	_relic_wave[p] = w
	b.offer_relics(w)

func _board_idle(b: SimWorld) -> bool:
	return b.director.queue_empty() and b.enemies.is_empty()

func _tick_clock() -> void:
	var v: Dictionary = rules["versus"]
	match clock_phase:
		PHASE_INITIAL:
			clock_timer -= 1
			if clock_timer <= 0:
				_start_global_wave()
		PHASE_RUNNING:
			since_wave += 1
			for b in boards:
				if not b.is_over() and _board_idle(b):
					clock_phase = PHASE_COUNTDOWN
					clock_timer = int(v["next_wave_ticks"])
					events.append({"type": "wave_clock", "wave": wave_global, "ticks": clock_timer})
					return
			if since_wave >= int(v["cap_ticks"]):
				_start_global_wave()
		PHASE_COUNTDOWN:
			since_wave += 1
			clock_timer -= 1
			if clock_timer <= 0:
				_start_global_wave()

## Naechste Welle bei allen noch spielenden Boards. Rundenbonus der gerade beendeten Welle fuer alle gleich.
func _start_global_wave() -> void:
	if wave_global >= int(rules["wave"]["win_wave"]):
		clock_phase = PHASE_END
		return
	for b in boards:
		if b.is_over():
			continue
		if wave_global > 0:
			b.pay_round_bonus(wave_global)
		b.director.start_external(b)
	wave_global += 1
	clock_phase = PHASE_RUNNING
	since_wave = 0
	events.append({"type": "global_wave_started", "wave": wave_global})

## Platzierung, Beste zuerst: noch Spielende nach Leben, Kills, Gold, Spieler-id; dann Ausgeschiedene, zuletzt Ausgeschiedene zuerst.
func ranking() -> Array[int]:
	var alive: Array[int] = []
	for p in players:
		if not eliminated.has(p):
			alive.append(p)
	alive.sort_custom(func(a: int, b: int) -> bool:
		var ba := board_of(a)
		var bb := board_of(b)
		if ba.lives != bb.lives:
			return ba.lives > bb.lives
		if ba.kills != bb.kills:
			return ba.kills > bb.kills
		var ga := ba.gold_of(a)
		var gb := bb.gold_of(b)
		return ga > gb if ga != gb else a < b)
	var out: Array[int] = alive
	for i in range(eliminated.size() - 1, -1, -1):
		out.append(eliminated[i])
	return out

func winner() -> int:
	var r := ranking()
	return r[0] if is_over() and not r.is_empty() else -1

func state_hash() -> int:
	var h := StateHash.new()
	h.add_all([tick, wave_global, clock_phase, clock_timer, since_wave, boards.size(), _initial_count])
	h.add_all(players)
	h.add_all(eliminated)
	h.add_all(bots)
	for p in bots:
		h.add(bot_level_of(p).hash())
	for p in players:
		h.add(int(_relic_wave.get(p, 0)))
	for b in boards:
		h.add(b.state_hash())
	return h.value()

func to_dict() -> Dictionary:
	var bs := []
	for b in boards:
		bs.append(b.to_dict())
	return {"seed": run_seed, "tick": tick, "wave": wave_global, "phase": clock_phase, "timer": clock_timer,
		"since": since_wave, "elim": eliminated.duplicate(), "players": players.duplicate(), "initial": _initial_count, "boards": bs,
		"bots": bots.duplicate(), "bot_state": bots.map(func(p): return _bots[p].state_ints()),
		"bot_lv": bots.map(func(p): return bot_level_of(p)),
		"relic_w": players.map(func(p): return int(_relic_wave.get(p, 0)))}

## Welt aus Snapshot; null bei ungueltigen Daten (nie ein Skriptfehler).
static func from_dict(d: Dictionary, p_rules: Dictionary, p_shop: Dictionary) -> VersusWorld:
	for k in ["seed", "tick", "wave", "phase", "timer", "since", "initial"]:
		if not (d.get(k) is int and d[k] >= -(1 << 40) and d[k] <= 1 << 40):
			push_warning("Versus-Snapshot abgelehnt: %s" % k)
			return null
	if not (d.get("elim") is Array and d.get("players") is Array and d.get("boards") is Array):
		push_warning("Versus-Snapshot abgelehnt: Listen fehlen")
		return null
	var n: int = d["players"].size()
	if n < 1 or n > 4 or d["boards"].size() != n or d["elim"].size() > n or not d["phase"] in [0, 1, 2, 3]:
		push_warning("Versus-Snapshot abgelehnt: Groessen")
		return null
	var w := VersusWorld.new(d["seed"])
	if not w.setup(p_rules, p_shop):
		return null
	var ids: Array[int] = []
	for p in d["players"]:
		if not (p is int and p >= 0 and p < w.players.size() and not ids.has(p)):
			push_warning("Versus-Snapshot abgelehnt: Spieler")
			return null
		ids.append(p)
	for p in d["elim"]:
		if not (p is int and ids.has(p) and not w.eliminated.has(p)):
			push_warning("Versus-Snapshot abgelehnt: Ausgeschiedene")
			return null
		w.eliminated.append(p)
	w.boards.clear()
	w.players = ids
	for i in n:
		if not d["boards"][i] is Dictionary:
			return null
		var b := SimWorld.from_dict(d["boards"][i], p_rules, p_shop)
		if b == null:
			return null
		w.boards.append(b)
	var bl = d.get("bots", [])
	var bs = d.get("bot_state", [])
	if not (bl is Array and bs is Array and bl.size() == bs.size() and bl.size() <= n):
		return null
	for i in bl.size():
		if not (bl[i] is int and ids.has(bl[i]) and not w.bots.has(bl[i]) and bs[i] is Array and bs[i].size() == 8):
			return null
		for v in bs[i]:
			if not (v is int and v >= 0 and v <= 1 << 40):
				return null
		w.bots.append(bl[i])
	var lvs = d.get("bot_lv", [])
	if not (lvs is Array and lvs.size() == bl.size()):
		return null
	for i in lvs.size():
		if not (lvs[i] is String and p_rules["versus"]["bot_levels"].has(lvs[i])):
			return null
		if lvs[i] != p_rules["versus"]["bot_level"]:
			w._levels[bl[i]] = lvs[i]
	var rw = d.get("relic_w", [])
	if not (rw is Array and rw.size() == n):
		return null
	for i in n:
		if not (rw[i] is int and rw[i] >= 0 and rw[i] <= 1000):
			return null
		w._relic_wave[ids[i]] = rw[i]
	for i in w.bots.size():
		w._make_bot(w.bots[i])
		w._bots[w.bots[i]].load_state_ints(bs[i])
	w.tick = d["tick"]
	w.wave_global = d["wave"]
	w.clock_phase = d["phase"]
	w.clock_timer = d["timer"]
	w.since_wave = d["since"]
	w._initial_count = d["initial"]
	return w
