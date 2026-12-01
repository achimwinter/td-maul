class_name ItemInfo
extends RefCounted
## Reine Anzeige-Texte aus den Daten (Shop-Definitionen) und Gebaeude-/Gegnerzustand.
## Kein Zustand, keine Sim-Schreibzugriffe; vollstaendig ueber tr() lokalisiert.

const TPS := SimWorld.TICKS_PER_SECOND

## Kurzbeschreibung der Rolle eines Shop-Gegenstands.
static func role_text(def: Dictionary) -> String:
	if def.get("kind", "") == "tower":
		return tr_("Trifft den nächsten Gegner im Radius.") if def.get("mode", "single") == "single" \
			else tr_("Trifft alle Gegner rund um das Ziel (Flächenschaden).")
	return ""

static func tr_(s: String) -> String:
	return TranslationServer.translate(s)

## Werte aus den Daten: "Schaden 5 · Reichweite 4.0 · Cooldown 0.50 s" bzw. Ertrag.
static func stat_line(def: Dictionary) -> String:
	if def.get("kind", "") == "tower":
		var s := tr_("Schaden %d · Reichweite %.1f · Cooldown %.2f s") % [int(def["damage"]), Fx.to_float(int(def["range"])), float(def["cooldown"]) / TPS]
		if int(def.get("radius", 0)) > 0:
			s += "\n" + tr_("Explosionsradius %.1f") % Fx.to_float(int(def["radius"]))
		return s
	return ""

## Mehrzeiliger Tooltip fuer einen Shop-Button.
static func shop_tooltip(name: String, def: Dictionary, price: int, hotkey: int) -> String:
	return "%s  [%d]\n%s\n%s\n%s" % [name, hotkey, role_text(def), stat_line(def), tr_("Preis: %d Gold") % price]

static func building_stats(b: Building) -> String:
	var t := b as Tower
	return tr_("Schaden %d · Reichweite %.1f · Cooldown %.2f s") % [t.damage, Fx.to_float(t.range_fx), float(t.cooldown) / TPS]

static func enemy_stats(e: Enemy) -> String:
	return tr_("HP %d / %d · Schaden an der Basis %d · Tempo %.1f") % [maxi(e.hp, 0), e.max_hp, e.damage, Fx.to_float(e.speed)]
