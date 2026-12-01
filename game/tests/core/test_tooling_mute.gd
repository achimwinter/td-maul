extends "res://tests/test_case.gd"
## Fallstrick WSLg: Test-Browser geben ihren Ton ueber PulseAudio am Windows-Ausgang des Entwicklers aus.
## Jedes tools/**/*.mjs muss Chrome ueber tools/web/chrome.mjs (spawnChrome: --mute-audio, PULSE_SERVER=/dev/null) starten,
## nie direkt per child_process.

func _mjs_files(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".mjs"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_mjs_files(dir.path_join(d), out)

func test_chrome_only_via_muted_helper() -> void:
	var root := ProjectSettings.globalize_path("res://").path_join("../tools").simplify_path()
	if not DirAccess.dir_exists_absolute(root):
		return   # Export/Container ohne tools/
	var files := []
	_mjs_files(root, files)
	assert_true(files.size() >= 3, "tools/*.mjs gefunden")
	for p in files:
		var s := FileAccess.get_file_as_string(p)
		if p.ends_with("/chrome.mjs"):
			assert_true(s.contains("--mute-audio") and s.contains("PULSE_SERVER"), "chrome.mjs muss muten")
			continue
		assert_true(not s.contains("child_process"), "%s startet Prozesse direkt (spawnChrome nutzen)" % p)
		assert_true(not s.contains("spawn(CHROME"), "%s: Chrome ohne --mute-audio" % p)
