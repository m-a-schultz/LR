extends Node
## Autoload "Sfx". Sound effects and music.
##
## Everything is synthesized at runtime as a placeholder. To use real audio,
## drop a file named after the sound into res://assets/audio/ (name.ogg, name.wav
## or name.mp3) and it replaces the placeholder. Music: assets/audio/music_w<N>.ogg
## (looping). Sounds are listed in SOUNDS below.

const RATE := 22050
const MUSIC_RATE := 11025
const SAVE_PATH := "user://audio.json"

const SOUNDS := ["click", "dig", "refill", "collect", "relic", "live", "trapped", "phase_out",
		"phase_in", "enthrall", "net", "sling", "hit", "shrine", "tide_warn", "tide_rise",
		"door", "caught", "beam", "jingle", "cry", "help"]

var music_vol := 0.7            # 0..1
var sfx_vol := 0.8

var _cache := {}                # name -> AudioStream
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}                 # name -> msec of last play
var _music: AudioStreamPlayer
var _music_world := -1
var _duck_tween: Tween
var _duck_db := 0.0             # current ducking offset on the Music bus
var _paused_db := 0.0
var _music_bus := -1
var _sfx_bus := -1
var _wrap := false              # music: notes running past the end wrap to the start


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()
	AudioServer.add_bus()
	_music_bus = AudioServer.bus_count - 1
	AudioServer.set_bus_name(_music_bus, "Music")
	AudioServer.set_bus_send(_music_bus, "Master")
	AudioServer.add_bus()
	_sfx_bus = AudioServer.bus_count - 1
	AudioServer.set_bus_name(_sfx_bus, "Sfx")
	AudioServer.set_bus_send(_sfx_bus, "Master")
	_apply_volumes()
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "Sfx"
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)


# ---- settings -----------------------------------------------------------

func set_music_vol(v: float) -> void:
	music_vol = clampf(v, 0.0, 1.0)
	_apply_volumes()
	_save_settings()


func set_sfx_vol(v: float) -> void:
	sfx_vol = clampf(v, 0.0, 1.0)
	_apply_volumes()
	_save_settings()


func _apply_volumes() -> void:
	if _music_bus < 0:
		return
	AudioServer.set_bus_volume_db(_music_bus, _lin_db(music_vol) + _duck_db + _paused_db)
	AudioServer.set_bus_volume_db(_sfx_bus, _lin_db(sfx_vol))


func _lin_db(v: float) -> float:
	return -80.0 if v <= 0.001 else linear_to_db(v)


func _save_settings() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"music": music_vol, "sfx": sfx_vol}))


func _load_settings() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if parsed is Dictionary:
		music_vol = float(parsed.get("music", music_vol))
		sfx_vol = float(parsed.get("sfx", sfx_vol))


# ---- playing ------------------------------------------------------------

## Play a sound. db is a volume offset, pitch a playback-speed multiplier.
func play(sound: String, db := 0.0, pitch := 1.0) -> void:
	if _players.is_empty():
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(sound, -1000)) < 45:
		return                                   # no machine-gunning the same sound
	_last[sound] = now
	var stream := _stream(sound)
	if stream == null:
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = stream
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


## Same, but quieter with distance (in tiles) from the player; silent when far away.
func play_near(sound: String, cell_dist: float, db := 0.0, pitch := 1.0) -> void:
	if cell_dist > 22.0:
		return
	play(sound, db - cell_dist * 1.1, pitch)


func _stream(sound: String) -> AudioStream:
	if _cache.has(sound):
		return _cache[sound]
	var s: AudioStream = _from_file("res://assets/audio/%s" % sound)
	if s == null:
		s = _synth(sound)
	_cache[sound] = s
	return s


func _from_file(base: String) -> AudioStream:
	for ext in ["ogg", "wav", "mp3"]:
		var p := "%s.%s" % [base, ext]
		if ResourceLoader.exists(p):
			return load(p)
	return null


# ---- music --------------------------------------------------------------

func play_music(world: int) -> void:
	if world == _music_world and _music.playing:
		return
	_music_world = world
	var s: AudioStream = _from_file("res://assets/audio/music_w%d" % world)
	if s == null:
		s = _make_music(world)
	_music.stream = s
	_music.volume_db = 0.0
	_music.play()


func stop_music() -> void:
	_music_world = -1
	_music.stop()


## Pull the music down (alien cries) or bring it back.
func duck(on: bool, secs := 0.6) -> void:
	if _duck_tween:
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.tween_method(func(v: float) -> void:
		_duck_db = v
		_apply_volumes(), _duck_db, -45.0 if on else 0.0, secs)


## Quieter music while the pause menu is open.
func set_paused(on: bool) -> void:
	_paused_db = -9.0 if on else 0.0
	_apply_volumes()


func reset_duck() -> void:
	if _duck_tween:
		_duck_tween.kill()
	_duck_db = 0.0
	_apply_volumes()


# ---- synthesis ----------------------------------------------------------

func _wav(samples: PackedFloat32Array, rate: int, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


## Adds a tone to buf. Frequency glides f0 -> f1; env is attack/decay shaped.
func _tone(buf: PackedFloat32Array, rate: int, start: float, dur: float, f0: float, f1: float,
		amp: float, wave := "sine", vib := 0.0, vib_hz := 6.0, attack := 0.01) -> void:
	var n := int(dur * rate)
	var i0 := int(start * rate)
	var phase := 0.0
	for i in n:
		var idx := i0 + i
		if idx >= buf.size():
			if not _wrap:
				break
			idx %= buf.size()
		var t := float(i) / float(n)
		var f := lerpf(f0, f1, t)
		if vib > 0.0:
			f *= 1.0 + vib * sin(TAU * vib_hz * float(i) / rate)
		phase += TAU * f / rate
		var v := sin(phase)
		if wave == "tri":
			v = asin(sin(phase)) * 2.0 / PI
		elif wave == "soft":
			v = sin(phase) + 0.3 * sin(phase * 2.0) + 0.1 * sin(phase * 3.0)
		var a := minf(float(i) / (attack * rate), 1.0) * pow(1.0 - t, 1.6)
		buf[idx] += v * a * amp


func _noise(buf: PackedFloat32Array, rate: int, start: float, dur: float, amp: float,
		lp := 0.3, sweep := 0.0) -> void:
	var n := int(dur * rate)
	var i0 := int(start * rate)
	var y := 0.0
	var k := lp
	for i in n:
		var idx := i0 + i
		if idx >= buf.size():
			break
		var t := float(i) / float(n)
		k = clampf(lp + sweep * t, 0.02, 1.0)
		y += (randf() * 2.0 - 1.0 - y) * k
		var a := minf(float(i) / (0.01 * rate), 1.0) * pow(1.0 - t, 1.4)
		buf[idx] += y * a * amp


func _synth(sound: String) -> AudioStream:
	var r := RATE
	var d := 0.6
	match sound:
		"click": d = 0.06
		"dig": d = 0.32
		"refill": d = 0.3
		"collect": d = 0.45
		"relic": d = 0.9
		"live": d = 0.9
		"trapped": d = 0.2
		"phase_out", "phase_in": d = 0.7
		"enthrall": d = 0.5
		"net": d = 0.4
		"sling": d = 0.2
		"hit": d = 0.25
		"shrine": d = 1.6
		"tide_warn": d = 1.0
		"tide_rise": d = 1.2
		"door": d = 0.3
		"caught": d = 1.0
		"beam": d = 1.6
		"jingle": d = 1.6
		"cry": d = 1.5
		"help": d = 0.25
	var b := PackedFloat32Array()
	b.resize(int(d * r))
	match sound:
		"click":
			_tone(b, r, 0.0, 0.05, 1200.0, 900.0, 0.35, "sine", 0.0, 6.0, 0.002)
		"dig":
			_noise(b, r, 0.0, 0.3, 0.35, 0.5, -0.4)
			_tone(b, r, 0.0, 0.3, 700.0, 160.0, 0.35, "tri")
		"refill":
			_tone(b, r, 0.0, 0.25, 110.0, 55.0, 0.7, "sine", 0.0, 6.0, 0.004)
			_noise(b, r, 0.0, 0.12, 0.2, 0.2)
		"collect":
			_tone(b, r, 0.0, 0.2, 880.0, 880.0, 0.4, "soft")
			_tone(b, r, 0.08, 0.35, 1318.0, 1318.0, 0.4, "soft")
		"relic":
			for i in 4:
				_tone(b, r, i * 0.09, 0.5, [784.0, 988.0, 1175.0, 1568.0][i], 0.0 + [784.0, 988.0, 1175.0, 1568.0][i], 0.28, "soft", 0.004, 5.0)
		"live":
			for i in 3:
				_tone(b, r, i * 0.12, 0.6, 440.0 * pow(1.26, i), 440.0 * pow(1.26, i) * 1.5, 0.25, "soft")
		"trapped":
			_tone(b, r, 0.0, 0.18, 240.0, 130.0, 0.5, "tri", 0.0, 6.0, 0.003)
		"phase_out":
			_tone(b, r, 0.0, 0.65, 1100.0, 380.0, 0.28, "sine", 0.03, 9.0, 0.05)
			_tone(b, r, 0.05, 0.6, 1650.0, 570.0, 0.14, "sine", 0.03, 11.0, 0.05)
		"phase_in":
			_tone(b, r, 0.0, 0.6, 380.0, 1100.0, 0.28, "sine", 0.03, 9.0, 0.2)
			_tone(b, r, 0.05, 0.55, 570.0, 1650.0, 0.14, "sine", 0.03, 11.0, 0.2)
		"enthrall":
			_tone(b, r, 0.0, 0.45, 420.0, 980.0, 0.35, "soft", 0.06, 22.0)
		"net":
			_noise(b, r, 0.0, 0.38, 0.5, 0.12, 0.35)
		"sling":
			_tone(b, r, 0.0, 0.16, 1500.0, 500.0, 0.4, "tri", 0.0, 6.0, 0.002)
			_noise(b, r, 0.0, 0.08, 0.2, 0.7)
		"hit":
			_tone(b, r, 0.0, 0.22, 150.0, 70.0, 0.7, "sine", 0.0, 6.0, 0.003)
			_noise(b, r, 0.0, 0.08, 0.3, 0.3)
		"shrine":
			for p in [[523.0, 0.5], [1046.0, 0.3], [1568.0, 0.2], [2093.0, 0.1], [2686.0, 0.06]]:
				_tone(b, r, 0.0, 1.5, p[0], p[0], p[1] * 0.5, "sine", 0.0, 6.0, 0.002)
		"tide_warn":
			_tone(b, r, 0.0, 0.95, 70.0, 110.0, 0.5, "sine", 0.0, 6.0, 0.35)
			_noise(b, r, 0.0, 0.95, 0.12, 0.05, 0.05)
		"tide_rise":
			_noise(b, r, 0.0, 1.15, 0.5, 0.03, 0.25)
		"door":
			_tone(b, r, 0.0, 0.28, 180.0, 120.0, 0.45, "tri", 0.0, 6.0, 0.01)
			_noise(b, r, 0.0, 0.12, 0.15, 0.1)
		"caught":
			_tone(b, r, 0.0, 0.95, 220.0, 880.0, 0.35, "soft", 0.02, 8.0, 0.1)
			_tone(b, r, 0.0, 0.95, 330.0, 1320.0, 0.2, "sine", 0.02, 8.0, 0.1)
		"beam":
			for i in 8:
				_tone(b, r, i * 0.1, 0.5, 523.0 * pow(1.122, i), 523.0 * pow(1.122, i), 0.22, "soft", 0.004, 5.0)
			_tone(b, r, 0.0, 1.5, 200.0, 1600.0, 0.15, "sine", 0.0, 6.0, 0.3)
		"jingle":
			var notes := [523.0, 659.0, 784.0, 1046.0, 1318.0]
			for i in notes.size():
				_tone(b, r, i * 0.11, 0.9 if i == notes.size() - 1 else 0.35, notes[i], notes[i], 0.32, "soft")
		"cry":
			_tone(b, r, 0.0, 1.4, 540.0, 300.0, 0.3, "soft", 0.03, 5.0, 0.08)
			_tone(b, r, 0.0, 1.4, 810.0, 450.0, 0.1, "sine", 0.03, 5.0, 0.08)
		"help":
			_tone(b, r, 0.0, 0.1, 600.0, 800.0, 0.35, "soft", 0.0, 6.0, 0.005)
			_tone(b, r, 0.09, 0.15, 800.0, 1000.0, 0.35, "soft", 0.0, 6.0, 0.005)
	return _wav(b, r)


## A generated looping bed: a soft pad on a four-chord cycle plus sparse plucks.
## Brighter and busier in world 1, thinner and lower by world 6.
func _make_music(world: int) -> AudioStream:
	_wrap = true
	var rate := MUSIC_RATE
	var bars := 4
	var bar_s := 3.2 - 0.1 * world            # slightly slower as the worlds go on
	var total := bar_s * bars
	var b := PackedFloat32Array()
	b.resize(int(total * rate))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + world
	# Roots in semitones from A3 (220 Hz), chord quality sets the scale per world.
	var progs := {
		1: [[0, 0], [5, 0], [7, 0], [3, 0]],          # major-ish, bright
		2: [[0, 1], [3, 0], [5, 1], [7, 1]],          # minor-ish
		3: [[0, 0], [2, 1], [5, 0], [7, 0]],
		4: [[0, 1], [5, 0], [3, 0], [7, 1]],
		5: [[0, 1], [8, 0], [3, 0], [10, 0]],
		6: [[0, 1], [1, 1], [8, 0], [7, 1]],          # unresolved
	}
	var prog: Array = progs.get(world, progs[1])
	var f0 := 220.0 * pow(2.0, (world - 1) * -0.5 / 12.0)
	var pad_amp := 0.12
	for bar in bars:
		var root: int = prog[bar][0]
		var minor: bool = prog[bar][1] == 1
		var third := 3 if minor else 4
		var st: Array = [root, root + third, root + 7]
		var t0 := bar * bar_s
		for s in st:
			var f := f0 * pow(2.0, float(s) / 12.0)
			_tone(b, rate, t0, bar_s + 0.6, f, f, pad_amp, "soft", 0.0, 6.0, 0.7)
		# Plucked melody from the chord tones and a pentatonic neighbour.
		var density := maxf(0.25, 0.85 - 0.11 * world)
		var scale: Array = [0, 3, 5, 7, 10] if minor else [0, 2, 4, 7, 9]
		for beat in 6:
			if rng.randf() > density:
				continue
			var semis: int = root + int(scale[rng.randi() % scale.size()]) + 12
			var f := f0 * pow(2.0, float(semis) / 12.0)
			_tone(b, rate, t0 + beat * (bar_s / 6.0), 0.9, f, f, 0.1, "sine", 0.0, 6.0, 0.005)
	_wrap = false
	return _wav(b, rate, true)
