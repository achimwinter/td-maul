class_name TowerValue
extends RefCounted
## Kennzahl "Effektwert" (EW) eines Turms aus seinen Shop-Daten, nur fuer Balancing/Tests/Berichte (nicht Teil der Sim, Floats erlaubt).
## EW ~ effektiver Schaden pro Sekunde inkl. Streuung/Kette, Gift, Ruestungsdurchschlag, Luftfaehigkeit/-bonus, Hinrichtung,
## Verlangsamung (als Unterstuetzung), Kopfgeld und Reichweite. Die Gewichte sind Annahmen (Platzhalter, ADR-0023); relevant sind Verhaeltnisse.
## Regel (Test `test_upgrade_balance`): Effektwert je Gold eines Upgrades <= Effektwert je Gold eines neuen Stufe-1-Turms.

const TPS := 20
const AREA_TARGETS_PER_TILE := 0.9   ## erwartete Zusatzziele je Kachel Explosionsradius
const CHAIN_HIT := 0.6               ## Wahrscheinlichkeit, dass ein Kettenziel vorhanden ist
const SLOW_SUPPORT := 40.0           ## EW je 100 % Verlangsamung bei voller Abdeckung (Slow unterstuetzt alle Tuerme)

static func effect_value(d: Dictionary) -> float:
	if d.get("mode", "") == "stone":
		return 0.0
	var cd := float(maxi(1, int(d["cooldown"])))
	var dps := float(d["damage"]) * TPS / cd
	var targets := 1.0
	if d["mode"] == "area":
		targets += AREA_TARGETS_PER_TILE * float(d["radius"]) / 1000.0
	elif int(d.get("chain", 0)) > 0:
		targets += CHAIN_HIT * float(d["chain"]) * float(d.get("chain_permille", 0)) / 1000.0
	var dot := float(int(d.get("poison_dmg", 0)) * (int(d.get("poison_ticks", 0)) / 10)) * TPS / cd * 0.5
	var v := (dps + dot) * targets
	if d.get("damage_type", "physical") == "physical":
		v *= 1.0 + 0.3 * float(d.get("armor_pierce_permille", 0)) / 1000.0
	if d.get("targets", "ground") == "both":
		v *= 1.2 * (1.0 + 0.2 * float(d.get("air_bonus_permille", 0)) / 1000.0)
	if int(d.get("execute_below_permille", 0)) > 0:
		v *= 1.0 + 0.2 * float(d["execute_below_permille"]) / 1000.0 * float(d.get("execute_bonus_permille", 0)) / 1000.0
	v *= 1.0 + 0.05 * float(d.get("kill_bonus", 0))
	v *= 1.0 + 0.5 * float(d.get("kill_bonus_permille", 0)) / 1000.0   # Seelen-Ernte (Meisterstufen)
	v *= 1.0 + 0.6 * float(d.get("multi", 0))                            # Mehrfachschuss: weitere Ziele
	v += SLOW_SUPPORT * float(d.get("aura_slow_permille", 0)) / 1000.0  # Aura: Verlangsamung ohne Schuss
	v += SLOW_SUPPORT * float(d.get("slow_permille", 0)) / 1000.0 * minf(1.0, float(d.get("slow_ticks", 0)) / cd)
	v *= 1.0 + 0.15 * (float(d["range"]) - 4000.0) / 1000.0
	return v

## Kette der Definitionen eines Turms: Stufe 1, 2, danach je Pfad. Rueckgabe {"a": [def1, def2, def3a, ...], "b": [...]} bzw.
## {"": [...]} bei linearen Typen (neutrale Tuerme).
static func chains(shop: Dictionary, type_id: String) -> Dictionary:
	var by_key := {}
	var tiers := 0
	for id in shop:
		var d: Dictionary = shop[id]
		if d["type"] == type_id:
			by_key["%d|%s" % [d["tier"], d.get("path", "")]] = d
			tiers = maxi(tiers, d["tier"])
	var out := {}
	var paths := ["a", "b"] if by_key.has("%d|a" % tiers) else [""]
	for p in paths:
		var ch := []
		for t in range(1, tiers + 1):
			var d: Dictionary = by_key.get("%d|" % t, by_key.get("%d|%s" % [t, p], {}))
			if not d.is_empty():
				ch.append(d)
		out[p] = ch
	return out
