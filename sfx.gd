extends Node
## Все звуки синтезируются кодом, внешние файлы не нужны.

const RATE := 22050
var sounds: Dictionary = {}

func _ready() -> void:
	sounds["click"] = _make(0.08, func(t: float) -> float: return randf_range(-1.0, 1.0) * exp(-t * 80.0))
	sounds["balls"] = _make(0.25, func(t: float) -> float: return randf_range(-0.5, 0.5) * absf(sin(t * 90.0)) * (1.0 - t * 4.0))
	sounds["step"] = _make(0.1, func(t: float) -> float: return sin(TAU * 70.0 * t) * exp(-t * 45.0))
	sounds["growl"] = _make(1.1, func(t: float) -> float: return (fposmod(t * 48.0, 1.0) - 0.5 + randf_range(-0.3, 0.3)) * sin(PI * t / 1.1))
	sounds["squeak"] = _make(0.35, func(t: float) -> float: return sin(TAU * (700.0 * t + 900.0 * t * t)) * 0.5 * (1.0 - t / 0.35))
	sounds["scream"] = _make(0.75, func(t: float) -> float: return sin(TAU * 1050.0 * t + 8.0 * sin(TAU * 19.0 * t)) * 0.48 * (1.0 - t / 0.75))
	_make_voices()
	sounds["heart"] = _make(0.35, func(t: float) -> float: return sin(TAU * 52.0 * t) * (exp(-t * 28.0) + 0.7 * exp(-absf(t - 0.17) * 40.0)))
	sounds["jump"] = _make(1.4, func(t: float) -> float: return (randf_range(-0.7, 0.7) + fposmod(t * 293.0, 1.0) - 0.5 + 0.55 * sin(TAU * 1247.0 * t)) * (1.0 - t / 1.4))
	sounds["drone"] = _make(4.0, func(t: float) -> float:
		var sub := sin(TAU * 22.0 * t) * 0.45 + sin(TAU * 23.8 * t) * 0.45
		var mid := sin(TAU * 41.0 * t) + sin(TAU * 43.5 * t) + 0.5 * sin(TAU * 61.25 * t)
		return clampf((sub + mid * 0.22 + randf_range(-0.04, 0.04)) * 0.65, -1.0, 1.0))
	sounds["drone"].loop_mode = AudioStreamWAV.LOOP_FORWARD
	sounds["squish"] = _make(0.55, func(t: float) -> float:
		var wet := sin(TAU * (85.0 + 40.0 * sin(t * 50.0)) * t) * exp(-t * 10.0)
		var splat := randf_range(-0.65, 0.65) * exp(-t * 18.0) * (0.5 + 0.5 * sin(t * 120.0))
		return clampf((wet + splat) * (1.0 - t / 0.55) * 1.3, -1.0, 1.0))
	sounds["crack"] = _make(0.38, func(t: float) -> float:
		var snap1 := randf_range(-1.0, 1.0) * exp(-t * 26.0)
		var snap2 := randf_range(-1.0, 1.0) * exp(-absf(t - 0.11) * 32.0) * 0.85
		return clampf((snap1 + snap2) * (1.0 - t / 0.38) * 1.2, -1.0, 1.0))
	sounds["tear"] = _make(0.65, func(t: float) -> float:
		var rip := (fposmod(t * 140.0 + sin(t * 45.0) * 2.0, 1.0) - 0.5) * randf_range(0.4, 1.0)
		return clampf(rip * sin(PI * t / 0.65) * 0.9, -1.0, 1.0))
	sounds["breath"] = _make(1.2, func(t: float) -> float:
		var env_b := sin(PI * t / 1.2)
		var rasp := randf_range(-1.0, 1.0) * (0.6 + 0.4 * sin(TAU * 14.0 * t))
		return clampf(rasp * env_b * 0.55, -1.0, 1.0))
	sounds["heartbeat"] = _make(0.65, func(t: float) -> float:
		var b1 := sin(TAU * 52.0 * t) * exp(-pow((t - 0.12) * 14.0, 2.0))
		var b2 := sin(TAU * 46.0 * t) * exp(-pow((t - 0.34) * 16.0, 2.0))
		return clampf((b1 + b2 * 0.85) * 1.4, -1.0, 1.0))
	sounds["drone"].loop_end = sounds["drone"].data.size() / 2
	play("drone", -10.0)
	_start_moonlight()

func _make(length: float, wave: Callable) -> AudioStreamWAV:
	var count := int(length * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var v: float = wave.call(float(i) / RATE)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	return s

func play(sound: String, db: float = -6.0) -> void:
	if not sounds.has(sound):
		return
	var p := AudioStreamPlayer.new()
	p.stream = sounds[sound]
	p.volume_db = db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

const SONATA := [
	[[37, 49], [56, 61, 64], 4],
	[[35, 47], [56, 61, 64], 4],
	[[33, 45], [57, 61, 64], 2], [[30, 42], [57, 62, 66], 2],
	[[32, 44], [56, 60, 66], 1], [[32, 44], [56, 61, 64], 1], [[32, 44], [56, 61, 63], 1], [[32, 44], [54, 60, 63], 1],
	[[37, 44, 49], [52, 56, 61], 1], [[], [56, 61, 64], 3],
]
const NOTE := 0.39

func _start_moonlight() -> void:
	var total := 0
	for row in SONATA:
		total += row[2] * 3
	var length := int(total * NOTE * RATE)
	var mix := PackedFloat32Array()
	mix.resize(length)
	var at := 0
	var last_bass: Array = []
	for row in SONATA:
		var bass: Array = row[0]
		var beats: int = row[2]
		if not bass.is_empty() and bass != last_bass:
			var hold := beats
			if bass[0] == 37 or bass[0] == 35:
				hold = 4
			for n in bass:
				_piano(mix, int(at * NOTE * RATE), n, hold * 3 * NOTE + 0.6, 0.13)
			last_bass = bass
		for b in beats:
			for n in row[1]:
				_piano(mix, int(at * NOTE * RATE), n, 1.4, 0.11)
				at += 1
	var data := PackedByteArray()
	data.resize(length * 2)
	for i in length:
		data.encode_s16(i * 2, int(clampf(mix[i], -1.0, 1.0) * 32000.0))
	var tune := AudioStreamWAV.new()
	tune.format = AudioStreamWAV.FORMAT_16_BITS
	tune.mix_rate = RATE
	tune.data = data
	tune.loop_mode = AudioStreamWAV.LOOP_FORWARD
	tune.loop_end = length
	var p := AudioStreamPlayer.new()
	p.stream = tune
	p.volume_db = -14.0
	p.pitch_scale = 0.89
	add_child(p)
	p.play()

func _piano(mix: PackedFloat32Array, start: int, midi: int, dur: float, vol: float) -> void:
	var f := 440.0 * pow(2.0, (midi - 69) / 12.0)
	var count := int(dur * RATE)
	var size := mix.size()
	for i in count:
		var t := float(i) / RATE
		var detune := 1.0 + 0.004 * sin(t * 2.3)
		var w := TAU * f * detune * t
		var tone := sin(w) + 0.35 * sin(2.0 * w) * exp(-t * 3.0) + 0.12 * sin(3.0 * w) * exp(-t * 5.0)
		var envelope := minf(t * 120.0, 1.0) * exp(-t * 1.8) * minf((dur - t) * 8.0, 1.0)
		var k := (start + i) % size
		mix[k] += tone * envelope * vol

const VOWELS := {"a": [1000.0, 1500.0], "i": [400.0, 2900.0], "u": [450.0, 1000.0], "e": [700.0, 2300.0]}

func _syllable(vowel: String, from: float, to: float, dur: float, breath: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(dur * RATE))
	var formants: Array = VOWELS[vowel]
	var amps: Array[float] = []
	for h in range(1, 13):
		var f := h * (from + to) / 2.0
		amps.append((exp(-pow((f - formants[0]) / 220.0, 2.0)) + 0.7 * exp(-pow((f - formants[1]) / 300.0, 2.0)) + 0.04) / sqrt(h))
	var phase := 0.0
	for i in out.size():
		var k := float(i) / out.size()
		phase += TAU * lerpf(from, to, k) * (1.0 + 0.035 * sin(TAU * 8.5 * i / RATE)) / RATE
		var v := 0.0
		for h in 12:
			v += sin(phase * (h + 1)) * amps[h]
		out[i] = (v * (1.0 - breath) * 0.5 + randf_range(-1.0, 1.0) * breath) * pow(sin(PI * k), 0.6)
	return out

func _voice(parts: Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	for p in parts:
		var wave := _syllable(p[0], p[1], p[2], p[3], p[5])
		var offset := data.size()
		data.resize(offset + (wave.size() + int(p[4] * RATE)) * 2)
		for i in wave.size():
			data.encode_s16(offset + i * 2, int(clampf(wave[i] * 0.8, -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	return s

func _make_voices() -> void:
	var giggle: Array = []
	for i in 6:
		giggle.append(["i" if i % 2 == 0 else "e", 520.0 - i * 18, 430.0 - i * 18, 0.1, 0.05, 0.15])
	sounds["giggle"] = _voice(giggle)
	var song: Array = []
	for f in [523.0, 440.0, 523.0, 440.0, 587.0, 523.0, 440.0, 415.0]:
		song.append(["a", f, f * 0.97, 0.38, 0.07, 0.08])
	sounds["song"] = _voice(song)
	sounds["cry"] = _voice([["u", 520.0, 390.0, 0.5, 0.2, 0.2], ["u", 560.0, 370.0, 0.7, 0.25, 0.2], ["a", 480.0, 330.0, 0.6, 0.1, 0.25]])
	sounds["scream"] = _voice([["a", 750.0, 1220.0, 0.25, 0.0, 0.25], ["a", 1220.0, 780.0, 0.75, 0.0, 0.3]])
	sounds["squeak"] = _voice([["e", 420.0, 780.0, 0.3, 0.0, 0.1]])
	sounds["whisper"] = _voice([["i", 280.0, 260.0, 0.25, 0.08, 1.0], ["a", 290.0, 270.0, 0.4, 0.15, 1.0], ["u", 270.0, 240.0, 0.5, 0.0, 1.0]])

func play_at(parent: Node3D, sound: String, db: float = 0.0) -> void:
	if not sounds.has(sound) or not is_instance_valid(parent):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = sounds[sound]
	p.volume_db = db
	p.unit_size = 5.0
	p.max_distance = 32.0
	p.pitch_scale = randf_range(0.88, 1.06)
	p.position.y = 1.2
	parent.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func play_at_pos(pos: Vector3, sound: String, db: float = -2.0) -> void:
	if not sounds.has(sound):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = sounds[sound]
	p.volume_db = db
	p.unit_size = 4.0
	p.max_distance = 25.0
	p.pitch_scale = randf_range(0.85, 1.05)
	p.position = pos + Vector3(0, 1.3, 0)
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func say(text: String, pitch: float = 1.8, rate: float = 0.95) -> void:
	var voices := DisplayServer.tts_get_voices_for_language("en")
	if voices.is_empty() or DisplayServer.tts_is_speaking():
		return
	DisplayServer.tts_speak(text, voices[0], 75, pitch, rate)
