class_name HeroUnit
extends RefCounted
## Eine gesendete Einheit auf einer Lane (Ganzzahlen). Werte sind beim Spawn durch die Upgrades des Absenders skaliert.

const LEN := 13

var id := 0
var type_idx := 0       ## Index in `HeroWorld.unit_ids`
var owner := 0          ## Absender (Spieler-id)
var target := 0         ## Lane-Besitzer (Spieler-id), dessen Team die Einheit angreift
var d := 0              ## Weg entlang der Lane (Zentikacheln)
var hp := 1
var hp_max := 1
var damage := 0
var armor := 0
var atk_cd := 0
var stun_until := 0
var slow_until := 0
var slow_pm := 0
var team := 0           ## Team des Lane-Besitzers (aus `target` abgeleitet, nicht im Hash)
var x := 0              ## Weltposition (aus `d` abgeleitet, nicht im Hash)
var y := 0
var alive := true

func to_ints() -> Array:
	return [id, type_idx, owner, target, d, hp, hp_max, damage, armor, atk_cd, stun_until, slow_until, slow_pm]

static func from_ints(a: Array) -> HeroUnit:
	var u := HeroUnit.new()
	u.id = a[0]
	u.type_idx = a[1]
	u.owner = a[2]
	u.target = a[3]
	u.d = a[4]
	u.hp = a[5]
	u.hp_max = a[6]
	u.damage = a[7]
	u.armor = a[8]
	u.atk_cd = a[9]
	u.stun_until = a[10]
	u.slow_until = a[11]
	u.slow_pm = a[12]
	return u
