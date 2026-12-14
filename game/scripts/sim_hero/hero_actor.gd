class_name HeroActor
extends RefCounted
## Zustand des Helden eines Spielers (Ganzzahlen, ADR-0026). Regeln stehen in `HeroWorld`.

const RANKS := 4            ## 3 Faehigkeiten + Ultimate
const LEN := 30             ## Laenge von `to_ints()`

var def_idx := 0            ## Index in `HeroWorld.hero_ids`
var x := 0
var y := 0
var hp := 1
var mana := 0
var level := 1
var xp := 0
var points := 1             ## freie Fertigkeitspunkte
var ranks: Array[int] = [0, 0, 0, 0]
var cds: Array[int] = [0, 0, 0, 0]   ## verbleibende Abklingzeit je Faehigkeit (Ticks)
var alive := true
var respawn_left := 0
var moving := false
var mx := 0
var my := 0
var atk_cd := 0
var attacks := 0            ## Angriffszaehler (kritische Treffer, kein Zufall)
var buff_until := 0         ## Tick, bis zu dem die Staerkung wirkt (0 = keine)
var b_as := 0               ## Staerkung: Angriffstempo (Promille)
var b_dmg := 0              ## Staerkung: Schaden (Promille)
var b_arm := 0              ## Staerkung: Ruestung
var b_spd := 0              ## Staerkung: Lauftempo (Promille)
var b_inv := 0              ## Staerkung: unverwundbar (0/1)
var kills := 0

func to_ints() -> Array:
	return [def_idx, x, y, hp, mana, level, xp, points, ranks[0], ranks[1], ranks[2], ranks[3],
		cds[0], cds[1], cds[2], cds[3], 1 if alive else 0, respawn_left, 1 if moving else 0, mx, my,
		atk_cd, attacks, buff_until, b_as, b_dmg, b_arm, b_spd, b_inv, kills]

## Aus `to_ints()` (Laenge und Wertebereich prueft `HeroWorld.from_dict`).
static func from_ints(a: Array) -> HeroActor:
	var h := HeroActor.new()
	h.def_idx = a[0]
	h.x = a[1]
	h.y = a[2]
	h.hp = a[3]
	h.mana = a[4]
	h.level = a[5]
	h.xp = a[6]
	h.points = a[7]
	h.ranks = [a[8], a[9], a[10], a[11]]
	h.cds = [a[12], a[13], a[14], a[15]]
	h.alive = a[16] == 1
	h.respawn_left = a[17]
	h.moving = a[18] == 1
	h.mx = a[19]
	h.my = a[20]
	h.atk_cd = a[21]
	h.attacks = a[22]
	h.buff_until = a[23]
	h.b_as = a[24]
	h.b_dmg = a[25]
	h.b_arm = a[26]
	h.b_spd = a[27]
	h.b_inv = a[28]
	h.kills = a[29]
	return h
