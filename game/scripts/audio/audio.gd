extends Node
## Autoload `Audio`: Busse Master/Music/SFX, Lautstärke-API, SFX-Pool mit Rate-/Polyphonie-Limit, Musik + Ambiente.
## Nur Darstellung/View: wird von WorldView/HUD aus runner.shots/runner.events/Zustandsänderungen gefüttert,
## nie aus der Sim. Zufall (Pitch) nur hier im View (eigener RNG, kein Sim-RNG).
## Web: der AudioContext startet erst nach der ersten Nutzereingabe; bis dahin wird nichts abgespielt (kein Fehler),
## danach starten Musik/Ambiente mit Fade-in.

const POOL_SIZE := 12
## Welt-SFX: max. neue Voices je 100 ms (normal / bei "Effekte reduzieren"); UI-/Meldungs-Sounds (pos=false) sind ausgenommen.
const WORLD_STARTS := 6
const WORLD_STARTS_REDUCED := 3
const MUSIC_PATH := "res://assets/audio/music/calm_loop.ogg"
const AMBIENCE_PATH := "res://assets/audio/music/wind_loop.ogg"
## Die generierte Musik ist leise (Mittel ca. -19 dBFS, Wind ca. -38 dBFS); frueher -2/-10 dB bei Music-Bus 0,5
## ergab im Browser praktisch Stille. Spitzen bleiben mit +4 dB bei ca. -2 dBFS.
## Wind (neu erzeugt, vorher war die Datei durch einen instabilen Filter fast stumm mit einem Knall): ca. -26 dBFS RMS -> mit -10 dB ca. -36.
const MUSIC_DB := 4.0
const AMBIENCE_DB := -10.0
const BUSES := ["Master", "Music", "SFX"]

var _pool: Array[AudioStreamPlayer] = []
var _streams := {}
var _active := {}                    ## Sound -> laufende Instanzen
var _limiter := RateLimiter.new()
var _budget := VoiceBudget.new()
var _rng := RandomNumberGenerator.new()
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _unlocked := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	for b in ["Music", "SFX"]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		p.finished.connect(_on_finished.bind(p))
		add_child(p)
		_pool.append(p)
	for sound in SoundMap.SOUNDS:
		_streams[sound] = load(SoundMap.path_of(sound))
	_music = _loop_player(MUSIC_PATH, MUSIC_DB)
	_ambience = _loop_player(AMBIENCE_PATH, AMBIENCE_DB)
	Settings.changed.connect(func(_k): _apply())
	_apply()
	get_tree().node_added.connect(_on_node_added)

func _loop_player(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Music"
	p.volume_db = db
	var s := load(path) as AudioStreamOggVorbis
	if s != null:
		s.loop = true
	p.stream = s
	add_child(p)
	return p

# --- Lautstärke / Einstellungen -------------------------------------------------

## bus: "Master" | "Music" | "SFX"; v: 0..1 (wird in Settings gespeichert).
func set_volume(bus: String, v: float) -> void:
	Settings.set_value("volume_" + bus.to_lower(), v)

func get_volume(bus: String) -> float:
	return float(Settings.get_value("volume_" + bus.to_lower()))

func set_mute(m: bool) -> void:
	Settings.set_value("mute", m)

func is_muted() -> bool:
	return bool(Settings.get_value("mute"))

func _apply() -> void:
	for b in BUSES:
		var i := AudioServer.get_bus_index(b)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, SoundMap.volume_to_db(get_volume(b)))
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), is_muted())

# --- Web-Autoplay: erst nach erster Eingabe -------------------------------------

func _input(event: InputEvent) -> void:
	if _unlocked:
		return
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch \
			or event is InputEventJoypadButton:
		if event.is_pressed():
			_unlock()

func _unlock() -> void:
	_unlocked = true
	for p in [_music, _ambience]:
		if p.stream != null:
			var target: float = p.volume_db
			p.volume_db = -40.0
			p.play()
			create_tween().tween_property(p, "volume_db", target, 3.0)

## Sicherheitsnetz: laeuft ein Loop nach dem Unlock nicht (z. B. Browser hat den AudioContext erst spaeter
## freigegeben oder das Abspielen wurde verworfen), wird er wieder gestartet. Nicht im Fade (Tween laeuft).
func _process(_delta: float) -> void:
	if not _unlocked:
		return
	for p in [_music, _ambience]:
		if p.stream != null and not p.playing and not p.stream_paused:
			p.play()

func is_unlocked() -> bool:
	return _unlocked

# --- SFX -----------------------------------------------------------------------

## Spielt einen SFX. pos = Weltposition (Pixel) für positionsabhängige Lautstärke, sonst Vector2.INF.
func play(sound: String, pos := Vector2.INF) -> void:
	if not _unlocked or not SoundMap.SOUNDS.has(sound):
		return
	var cfg: Dictionary = SoundMap.SOUNDS[sound]
	if _active.get(sound, 0) >= int(cfg["poly"]):
		return
	var db: float = cfg["db"]
	if cfg["pos"] and pos.is_finite():
		db += SoundMap.attenuation_db(_camera_distance(pos))
		if db == -INF:
			return
	var now := Time.get_ticks_msec() / 1000.0
	if not _limiter.allow(sound, now, float(cfg["min_interval"])):
		return
	if cfg["pos"]:
		_budget.max_starts = WORLD_STARTS_REDUCED if bool(Settings.get_value("reduce_effects")) else WORLD_STARTS
		if not _budget.allow(now):
			return
	for p in _pool:
		if not p.playing:
			p.stream = _streams[sound]
			p.volume_db = db
			p.pitch_scale = 1.0 + _rng.randf_range(-1.0, 1.0) * float(cfg["pitch"])
			p.set_meta("snd", sound)
			_active[sound] = _active.get(sound, 0) + 1
			p.play()
			return

func _on_finished(p: AudioStreamPlayer) -> void:
	var s: String = p.get_meta("snd", "")
	if s != "":
		_active[s] = maxi(0, _active.get(s, 0) - 1)
		p.set_meta("snd", "")

func _camera_distance(pos: Vector2) -> float:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return 0.0
	return (pos - cam.get_screen_center_position()).length() * cam.zoom.x

# --- UI-Klicks für alle Buttons (auch Menü/HUD), ohne Änderung an deren Code ------

func _on_node_added(n: Node) -> void:
	if n is BaseButton:
		n.pressed.connect(func(): play("ui_click"))
		n.mouse_entered.connect(func(): play("ui_hover"))
