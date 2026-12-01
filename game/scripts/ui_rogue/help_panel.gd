class_name RogueHelpPanel
extends OverlayPanel
## Hilfe-Seite: Spielprinzip kurz und Steuerung (Maus/Tastatur/Touch).

func min_width() -> float:
	return 560.0

func build() -> void:
	set_title(tr("Hilfe und Steuerung"))
	content.add_child(_text(tr("Gegner laufen auf der Straße zur Basis. Baue Türme an die Straße, damit sie unterwegs fallen. Mit Gold kaufst du Türme und Hilfsgebäude, mit Erfahrung steigst du auf und wählst Belohnungen. Fällt die Basis, ist das Spiel vorbei.")))
	content.add_child(_text(tr("Steuerung\n1-4: Gebäude wählen · Linksklick auf Kachel: bauen · Linksklick auf Gebäude: Upgrades\nRechtsklick oder Esc: Auswahl abbrechen · Leertaste: Pause (nur Solo)\nMausrad: Zoom · Mittlere Maustaste oder WASD/Pfeiltasten: Karte verschieben\nTouch: Antippen = Klick, ein Finger ziehen = verschieben, zwei Finger = Zoom")))
	content.add_child(button(tr("Schließen"), close, "Primary"))

func _text(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(min_width() - 20, 0)
	return l
