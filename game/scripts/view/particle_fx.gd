class_name ParticleFx
extends Node2D
## Gepoolte CPUParticles2D-Bursts (Münzen, EXP (Rogue), Funken, Rauch). CPUParticles2D, weil GPUParticles2D im Web
## (GL Compatibility) unnötig riskant ist. Nur Darstellung.

const KINDS := {
	"coin":  {"tex": "res://assets/particles/coin.png", "pool": 32, "amount": 5, "life": 0.95, "vel": [70.0, 120.0], "spread": 38.0,
			"dir": Vector2(0, -1), "grav": Vector2(0, 300), "scale": [0.5, 0.75], "add": false},
	"exp":   {"tex": "res://assets/particles/exp.png", "pool": 32, "amount": 5, "life": 1.1, "vel": [20.0, 55.0], "spread": 180.0,
			"dir": Vector2(0, -1), "grav": Vector2(0, -35), "scale": [0.5, 0.8], "add": true},
	"spark": {"tex": "res://assets/particles/spark.png", "pool": 24, "amount": 10, "life": 0.45, "vel": [60.0, 150.0], "spread": 180.0,
			"dir": Vector2(0, -1), "grav": Vector2(0, 220), "scale": [0.5, 1.0], "add": true},
	"leaf":  {"tex": "res://assets/particles/leaf.png", "pool": 16, "amount": 6, "life": 0.8, "vel": [30.0, 80.0], "spread": 180.0,
			"dir": Vector2(0, -1), "grav": Vector2(0, 90), "scale": [0.6, 1.0], "add": false},
	"bone":  {"tex": "res://assets/particles/bone.png", "pool": 16, "amount": 6, "life": 0.6, "vel": [60.0, 140.0], "spread": 180.0,
			"dir": Vector2(0, -1), "grav": Vector2(0, 320), "scale": [0.6, 1.0], "add": false},
	"soul":  {"tex": "res://assets/particles/soul.png", "pool": 16, "amount": 6, "life": 0.9, "vel": [15.0, 50.0], "spread": 180.0,
			"dir": Vector2(0, -1), "grav": Vector2(0, -60), "scale": [0.6, 1.1], "add": true},
	"smoke": {"tex": "res://assets/particles/smoke.png", "pool": 16, "amount": 6, "life": 0.8, "vel": [8.0, 28.0], "spread": 180.0,
			"dir": Vector2(0, -1), "grav": Vector2(0, -24), "scale": [0.5, 1.0], "add": false},
}

var _pools := {}   ## kind -> Array[CPUParticles2D]
var _next := {}

func _ready() -> void:
	for kind in KINDS:
		var cfg: Dictionary = KINDS[kind]
		var arr: Array[CPUParticles2D] = []
		var tex: Texture2D = load(cfg["tex"])
		for i in int(cfg["pool"]):
			var p := CPUParticles2D.new()
			p.emitting = false
			p.one_shot = true
			p.explosiveness = 1.0
			p.amount = cfg["amount"]
			p.lifetime = cfg["life"]
			p.texture = tex
			p.direction = cfg["dir"]
			p.spread = cfg["spread"]
			p.initial_velocity_min = cfg["vel"][0]
			p.initial_velocity_max = cfg["vel"][1]
			p.gravity = cfg["grav"]
			p.scale_amount_min = cfg["scale"][0]
			p.scale_amount_max = cfg["scale"][1]
			p.angle_min = -40.0
			p.angle_max = 40.0
			p.color_ramp = _fade_ramp(kind == "smoke")
			if kind == "smoke":
				p.scale_amount_curve = _grow_curve()
			if cfg["add"]:
				var mat := CanvasItemMaterial.new()
				mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
				p.material = mat
			add_child(p)
			arr.append(p)
		_pools[kind] = arr
		_next[kind] = 0

static func _fade_ramp(soft: bool) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.55 if soft else 1.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.6, Color(1, 1, 1, 0.45 if soft else 1.0))
	return g

static func _grow_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, 0.5))
	c.add_point(Vector2(1, 1.4))
	return c

func burst(kind: String, pos: Vector2, color := Color.WHITE) -> void:
	var arr: Array = _pools[kind]
	var n := arr.size()
	var i: int = _next[kind]
	# freien (fertigen) Emitter bevorzugen; sonst den aeltesten ueberschreiben
	for k in n:
		var cand: CPUParticles2D = arr[(i + k) % n]
		if not cand.emitting:
			i = (i + k) % n
			break
	_next[kind] = (i + 1) % n
	var p: CPUParticles2D = arr[i]
	p.global_position = pos
	p.color = color
	p.restart()
	p.emitting = true

## Alle laufenden Partikel entfernen (z.B. bei Neustart).
func clear_all() -> void:
	for kind in _pools:
		for p in _pools[kind]:
			p.emitting = false
			p.restart()
			p.emitting = false
