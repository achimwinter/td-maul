class_name SoundMap
extends RefCounted
## Reine Zuordnung Sim-Ereignis/Zustandsänderung -> Sound-Name und Abspiel-Parameter (kein Audio-Zugriff, testbar).
## Parameter: min_interval (s, Rate-Limit pro Sound), poly (max. gleichzeitige Instanzen),
## db (Grundlautstärke), pitch (+/- Zufallsspanne, nur View-RNG), pos (positionsabhängig leiser).

const DIR := "res://assets/audio/sfx/"

const SOUNDS := {
	"shot_single":    {"min_interval": 0.05, "poly": 4, "db": -8.0, "pitch": 0.08, "pos": true},
	"shot_area":      {"min_interval": 0.08, "poly": 3, "db": -6.0, "pitch": 0.06, "pos": true},
	"hit":            {"min_interval": 0.06, "poly": 3, "db": -16.0, "pitch": 0.15, "pos": true},
	"enemy_die":      {"min_interval": 0.05, "poly": 4, "db": -10.0, "pitch": 0.12, "pos": true},
	"base_hit":       {"min_interval": 0.25, "poly": 2, "db": -2.0, "pitch": 0.04, "pos": false},
	"buy":            {"min_interval": 0.08, "poly": 2, "db": -8.0, "pitch": 0.03, "pos": false},
	"place":          {"min_interval": 0.08, "poly": 2, "db": -6.0, "pitch": 0.05, "pos": true},
	"upgrade":        {"min_interval": 0.10, "poly": 2, "db": -7.0, "pitch": 0.02, "pos": false},
	"levelup":        {"min_interval": 0.50, "poly": 1, "db": -4.0, "pitch": 0.0, "pos": false},
	"levelup_choice": {"min_interval": 0.20, "poly": 1, "db": -6.0, "pitch": 0.0, "pos": false},
	"coin":           {"min_interval": 0.25, "poly": 2, "db": -14.0, "pitch": 0.08, "pos": true},
	"exp":            {"min_interval": 0.25, "poly": 2, "db": -14.0, "pitch": 0.08, "pos": true},
	"wave_start":     {"min_interval": 1.00, "poly": 1, "db": -5.0, "pitch": 0.0, "pos": false},
	"game_over":      {"min_interval": 2.00, "poly": 1, "db": -3.0, "pitch": 0.0, "pos": false},
	"ui_click":       {"min_interval": 0.03, "poly": 2, "db": -9.0, "pitch": 0.02, "pos": false},
	"ui_hover":       {"min_interval": 0.05, "poly": 1, "db": -18.0, "pitch": 0.02, "pos": false},
}

static func path_of(sound: String) -> String:
	return DIR + sound + ".wav"

## Sim-Ereignis (world.events) -> Sound-Name ("" = kein Sound).
static func for_event(ev: Dictionary) -> String:
	match ev.get("type", ""):
		"enemy_died":
			return "enemy_die"
		"enemy_reached_goal", "enemy_reached_base":   # Maul: Ziel, Rogue: Basis
			return "base_hit"
		"utility_produced":   # nur Rogue
			return "coin" if ev.get("kind", "") == "gold" else "exp"
	return ""

static func for_shot(mode: String) -> String:
	return "shot_area" if mode == "area" else "shot_single"

## Lautstärke-Abschlag nach Abstand zur Kamera (Bildschirm-Pixel): nah = 0 dB, weit = leiser, sehr weit = hörbar aus (-INF).
static func attenuation_db(dist_px: float) -> float:
	const NEAR := 350.0
	const FAR := 1400.0
	if dist_px <= NEAR:
		return 0.0
	if dist_px >= FAR:
		return -INF
	return -24.0 * (dist_px - NEAR) / (FAR - NEAR)

## Lautstärke 0..1 (linear) -> dB; 0 = praktisch stumm (-80 dB).
static func volume_to_db(v: float) -> float:
	return -80.0 if v <= 0.001 else maxf(-80.0, linear_to_db(v))
