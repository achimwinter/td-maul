extends "res://tests/test_case.gd"
## Pegel-Wächter fuer die Musik-Assets (PO: "Musik wird lauter und leiser"): Der Wind war durch einen instabilen Filter fast
## stumm mit einem Knall; die Musik schwankte um 2,3 dB je Sekunde. Misst 1-s-Fenster-RMS ueber den vollen Loop (nativ, ohne Audio-Autoload).

const WINDOW := 22050   ## Frames je Sekunde (Quell-Abtastrate beider Loops)

func _levels(path: String) -> Array:
	var s: AudioStream = load(path)
	var pb: AudioStreamPlayback = s.instantiate_playback()
	pb.start()
	var out: Array = []
	var secs := int(s.get_length()) - 1
	for i in secs:
		var buf: PackedVector2Array = pb.mix_audio(1.0, WINDOW)
		var e := 0.0
		for v in buf:
			e += v.x * v.x
		out.append(10.0 * log(maxf(e / float(buf.size()), 1e-12)) / log(10.0))
	return out

func test_music_rms_is_steady() -> void:
	var l := _levels("res://assets/audio/music/calm_loop.ogg")
	assert_true(l.size() >= 55, "Loop lang genug")
	assert_true(l.max() - l.min() < 1.5, "Musik-RMS schwankt %.1f dB" % (l.max() - l.min()))

func test_wind_has_no_dead_air_or_bursts() -> void:
	var l := _levels("res://assets/audio/music/wind_loop.ogg")
	assert_true(l.size() >= 35, "Loop lang genug")
	assert_true(l.min() > -40.0, "Wind-Stille/Ausfall bei %.1f dB" % l.min())
	assert_true(l.max() < -12.0, "Wind zu laut/Knall %.1f dB" % l.max())
	assert_true(l.max() - l.min() < 12.0, "Wind-Schwankung %.1f dB" % (l.max() - l.min()))
