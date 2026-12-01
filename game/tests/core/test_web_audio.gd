extends "res://tests/test_case.gd"
## Web-Audio: Im Web-Export ist die Standard-Wiedergabe "Sample" (Web-Audio-Samples); damit blieb das Spiel
## im Browser stumm (gemessen per tools/web/audio_probe.mjs). Es muss "Stream" (0) sein.

func test_web_playback_type_is_stream() -> void:
	assert_eq(int(ProjectSettings.get_setting("audio/general/default_playback_type.web", 1)), 0)
