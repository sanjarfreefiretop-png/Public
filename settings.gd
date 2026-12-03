extends RefCounted
## Настройки и прогресс. Хранятся в user://save.cfg.

const PATH := "user://save.cfg"
static var volume := 0.8
static var sens := 1.0
static var fullscreen := false
static var scares := true
static var unlocked := 1
static var night := 1
static var loaded := false

const NIGHTS := {
	1: {"title": "Night 1. First Visit", "time": 240.0, "speed": 0.85, "doll": false, "drain": 0.7,
		"story": "You live under a bed in Playroom 0.\nTonight the children came with flashlights. They are looking for you."},
	2: {"title": "Night 2. The Doll Wakes", "time": 300.0, "speed": 1.0, "doll": true, "drain": 1.0,
		"story": "The children are back. Something else has opened its eyes.\nDon't turn your back on the doll."},
	3: {"title": "Night 3. The Last One", "time": 360.0, "speed": 1.18, "doll": true, "drain": 1.3,
		"story": "They are not as afraid as before.\nSurvive this night."},
}

static func load_once() -> void:
	if loaded:
		return
	loaded = true
	var f := ConfigFile.new()
	if f.load(PATH) == OK:
		volume = f.get_value("s", "volume", volume)
		sens = f.get_value("s", "sens", sens)
		fullscreen = f.get_value("s", "fullscreen", fullscreen)
		scares = f.get_value("s", "scares", scares)
		unlocked = f.get_value("s", "unlocked", unlocked)
	apply()

static func save() -> void:
	var f := ConfigFile.new()
	f.set_value("s", "volume", volume)
	f.set_value("s", "sens", sens)
	f.set_value("s", "fullscreen", fullscreen)
	f.set_value("s", "scares", scares)
	f.set_value("s", "unlocked", unlocked)
	f.save(PATH)

static func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
