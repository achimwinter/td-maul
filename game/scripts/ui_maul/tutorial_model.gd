class_name TutorialModel
extends RefCounted
## Zustandsmaschine des Solo-Tutorials (reine Logik, ohne Nodes). Sie BEOBACHTET nur: der Controller
## fuettert pro Frame ein Beobachtungs-Dictionary (aus Sim-Lesezugriffen und UI-Zustand); es gibt keine
## Sonderregeln in der Sim. Texte sind tr()-Schluessel (siehe locale/translations.csv).
##
## Beobachtung (`obs`): cam_moved, cam_zoomed (bool), selected_item (String), tower_item (String),
## selected_is_tower (bool), towers (int), ready (bool: Bereit gedrueckt oder Welle schon gestartet).

enum Pace { PAUSE, RUN, FAST }   ## Zeitlauf waehrend des Schritts (nur ueber runner.speed, Solo)

## Schritt: id, kind ("info" = Weiter-Knopf, "action" = wartet auf Spieler), target (Hervorhebung), pace.
const STEPS := [
	{"id": "welcome", "kind": "info", "target": "", "pace": Pace.PAUSE},
	{"id": "base", "kind": "info", "target": "world:base", "pace": Pace.PAUSE},
	{"id": "camera", "kind": "action", "target": "", "pace": Pace.PAUSE},
	{"id": "select_tower", "kind": "action", "target": "shop:tower", "pace": Pace.PAUSE},
	{"id": "place_tower", "kind": "action", "target": "world:build_spot", "pace": Pace.RUN},
	{"id": "maze", "kind": "info", "target": "ui:path", "pace": Pace.PAUSE},
	{"id": "upgrade", "kind": "info", "target": "", "pace": Pace.PAUSE},
	{"id": "ready", "kind": "action", "target": "ui:ready", "pace": Pace.RUN},
	{"id": "finish", "kind": "info", "target": "", "pace": Pace.PAUSE},
]

var index := 0
var finished := false      ## beendet (fertig oder uebersprungen)
var skipped := false

func count() -> int:
	return STEPS.size()

func current() -> Dictionary:
	return STEPS[mini(index, STEPS.size() - 1)]

## Info-Schritt bestaetigt (Weiter-Knopf) bzw. beliebigen Schritt ueberspringen.
func advance() -> void:
	if finished:
		return
	index += 1
	if index >= STEPS.size():
		finished = true

func skip_all() -> void:
	finished = true
	skipped = true

## Wertet die Beobachtung aus; schaltet Aktionsschritte weiter, deren Bedingung erfuellt ist.
## Gibt true zurueck, wenn sich der aktuelle Schritt geaendert hat.
func update(obs: Dictionary) -> bool:
	var changed := false
	while not finished and current()["kind"] == "action" and is_done(String(current()["id"]), obs):
		advance()
		changed = true
	return changed

static func is_done(step_id: String, obs: Dictionary) -> bool:
	match step_id:
		"camera":
			return bool(obs.get("cam_moved", false)) or bool(obs.get("cam_zoomed", false))
		"select_tower":
			return obs.get("selected_item", "") == obs.get("tower_item", "#") or int(obs.get("towers", 0)) >= 1
		"place_tower":
			return int(obs.get("towers", 0)) >= 1
		"ready":
			return bool(obs.get("ready", false))
	return false

static func tr_(s: String) -> String:
	return TranslationServer.translate(s)

## Anzeigetext (lokalisiert) eines Schritts.
static func step_text(id: String) -> String:
	match id:
		"welcome": return tr_("Willkommen bei TD Maul! Gegner laufen vom Start (grün) über drei Checkpoints zum Ziel (Schloss). Es gibt keine feste Straße: Du baust sie selbst mit deinen Türmen. Während Erklärungen läuft das Spiel nicht.")
		"base": return tr_("Das ist dein Ziel. Erreicht ein Gegner es, verlierst du Leben (Herz oben). Die goldene Linie zeigt den kürzesten Weg, den alle Gegner nehmen.")
		"camera": return tr_("Verschiebe die Karte: WASD/Pfeiltasten, mittlere Maustaste ziehen oder mit einem Finger wischen. Zoom: Mausrad oder zwei Finger.")
		"select_tower": return tr_("Türme kaufst du mit Gold. Unten siehst du die Türme deiner Fraktion mit Preis (Taste 1-5, der Stein ist ein einfacher Wegblocker). Wähle einen Turm (Taste 1); beim Daraufzeigen siehst du die Werte.")
		"place_tower": return tr_("Klicke auf die markierte Kachel, um zu bauen (Touch: zweimal antippen). Grün heißt erlaubt, rot nicht möglich; der Grund steht dabei. Der Kreis zeigt die Reichweite.")
		"maze": return tr_("Türme sind auch Mauern: Die Gegner weichen aus und nehmen immer den kürzesten freien Weg. Baue Wände, damit der Weg länger wird (Anzeige Weg oben), dann stehen sie länger im Feuer. Ein Weg muss immer frei bleiben. Verkaufen: Turm anklicken.")
		"upgrade": return tr_("Gold hast du auch für Verbesserungen: Turm anklicken und Verbessern (Taste U) wählen, bis Stufe 5. Ab Stufe 3 wählst du einen Spezialisierungspfad A oder B (Taste U/I, dauerhaft) mit unterschiedlichen Effekten, teils auch gegen Flieger. Verkaufen erstattet die Hälfte des investierten Golds. Alles nur in der Bauphase.")
		"ready": return tr_("Die Bauphase endet nach dem Countdown oder sobald alle Bereit drücken. Drücke jetzt Bereit (Taste B), um die erste Welle zu starten.")
		"finish": return tr_("Geschafft! Baue ein Labyrinth, verlängere den Weg und halte bis zur letzten Welle durch. Das Tutorial kannst du im Menü jederzeit wiederholen. Viel Erfolg!")
	return ""
