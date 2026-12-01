class_name HelpPanel
extends OverlayPanel
## Hilfe-Seite: Spielprinzip kurz und Steuerung (Maus/Tastatur/Touch).

func min_width() -> float:
	return 560.0

func build() -> void:
	set_title(tr("Hilfe und Steuerung"))
	content.add_child(_text(tr("Gegner laufen vom Start der Reihe nach über drei Checkpoints zum Ziel. Es gibt keine feste Straße: Deine Türme sind zugleich Mauern, und die Gegner nehmen immer den kürzesten freien Weg. Baue ein Labyrinth, damit sie lange im Feuer laufen; ein Weg muss aber immer frei bleiben. Mit Bereit beendest du die Bauphase früher (im Koop müssen alle bereit sein). Türme deiner Fraktion kaufst du mit Gold und platzierst sie frei, so viele du dir leisten kannst; jeder Turm lässt sich gegen Gold bis Stufe 5 verbessern (ab Stufe 3 mit Pfadwahl A/B), Steine (10 Gold) sind einfache Wegblocker. Verkaufen erstattet die Hälfte des investierten Golds. Bauen, Verbessern und Verkaufen geht nur in der Bauphase. Erreichen Gegner das Ziel, verlierst du Leben; bei 0 ist das Spiel verloren, nach der letzten Welle gewonnen.")))
	content.add_child(_text(tr("Steuerung\n1-5: Turm kaufen/wählen · Linksklick auf Kachel: platzieren · Linksklick auf Turm: auswählen, U: verbessern, X: verkaufen\nB: Bereit · P: Weg ein/aus · Rechtsklick oder Esc: Auswahl abbrechen · Leertaste: Pause (nur Solo)\nMausrad: Zoom · Mittlere Maustaste oder WASD/Pfeiltasten: Karte verschieben\nTouch: Antippen = Vorschau, nochmal antippen = bauen, ein Finger ziehen = verschieben, zwei Finger = Zoom")))
	content.add_child(button(tr("Schließen"), close, "Primary"))

func _text(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(min_width() - 20, 0)
	return l
