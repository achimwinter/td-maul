extends "res://tests/test_case.gd"
## Web-Audio: Im Web-Export ist die Standard-Wiedergabe "Sample" (Web-Audio-Samples); damit blieb das Spiel
## im Browser stumm (gemessen per tools/web/audio_probe.mjs). Es muss "Stream" (0) sein.

func test_web_playback_type_is_stream() -> void:
	assert_eq(int(ProjectSettings.get_setting("audio/general/default_playback_type.web", 1)), 0)

## Der Web-Audio-Ringpuffer im Single-Thread-Export wird vom Hauptthread gefuellt; bei 15 ms (Standard) setzt die Musik schon bei
## 20 ms Frame-Spitzen aus (gemessen, docs/PERF.md). Mindestens 150 ms halten.
func test_output_latency_is_buffered() -> void:
	assert_true(int(ProjectSettings.get_setting("audio/driver/output_latency.web", 15)) >= 150, "output_latency zu klein")

func test_voice_budget_caps_starts_per_window() -> void:
	var b := VoiceBudget.new()
	b.max_starts = 3
	var ok := 0
	for i in 10:
		if b.allow(1.0 + i * 0.001):
			ok += 1
	assert_eq(ok, 3)
	assert_true(b.allow(1.2), "neues Fenster")   # 100 ms vorbei
	b.reset()
	assert_true(b.allow(1.2))
