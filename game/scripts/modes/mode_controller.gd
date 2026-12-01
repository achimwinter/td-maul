class_name ModeController
extends Node
## Darstellung und Eingabe eines Spielmodus (ADR-0019): baut Welt-Ansicht, HUD und Tutorial und
## verarbeitet Tasten/Klicks. `Main` ist nur noch Huelle (Menue, Pause, Netz) und spricht ausschliesslich
## diese Schnittstelle an; Unterklassen leben in `ui_<modus>/` und duerfen ihre Modus-Klassen kennen.

signal restart_requested   ## "Neues Spiel" aus dem Game-Over-Overlay
signal menu_requested      ## Pause-Knopf im HUD
signal dev_before_shot     ## Dev-Hook: Main darf vor dem Screenshot ein Overlay oeffnen

## Nur als Node typisiert (kein Zyklus LevelRunner -> GameMode -> ModeController); Unterklassen casten.
var runner: Node
var cam: Node

## Kinder aufbauen (Ansicht, HUD, Tutorial). Wird einmal von Main gerufen, bevor das Spiel startet.
func setup(p_runner: Node, p_cam: Node) -> void:
	runner = p_runner
	cam = p_cam

## Hilfeseite des Modus (Overlay-Panel auf der gegebenen Ebene).
func create_help(_layer: int) -> OverlayPanel:
	return null

func set_game_visible(_v: bool) -> void:
	pass

## Neue/ersetzte Welt ist da: Auswahl zuruecksetzen, Kamera einpassen.
func enter_game() -> void:
	pass

## Jeden Frame (nur mit laufender Welt): Hover/Vorschau.
func update_frame() -> void:
	pass

## Esc: Auswahl/Modus abbrechen. true = verbraucht (dann kein Pausemenue).
func cancel_selection() -> bool:
	return false

## Modusspezifische Tasten und Mausklicks (Esc/Leertaste behandelt Main).
func handle_input(_event: InputEvent) -> void:
	pass

func start_tutorial() -> void:
	pass

func stop_tutorial() -> void:
	pass

## Dev: Tutorial-Schritt weiterschalten (Screenshot-Hook).
func advance_tutorial(_steps: int) -> void:
	pass

## Dev-Hook `--shot=`: Autoplay und Screenshot.
func dev_screenshot(_path: String) -> void:
	pass

func is_mouse_over_ui() -> bool:
	return false
