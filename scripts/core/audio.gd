extends Node
## Audio (autoload): buses, music, one-shot effects and looping effects.
##
## Sound effects are synthesized once at start-up into AudioStreamWAV
## resources (noise bursts and short decaying tones), so the project ships
## no effect files and the web download stays small. Music is a licensed
## recording loaded from assets/audio.

const RATE := 22050
## The café playlist. Tracks alternate, so the music never just stops.
const PLAYLIST := ["res://assets/audio/lobby_time.mp3", "res://assets/audio/bossa_antigua.mp3"]

var _sfx := {}                      # name -> AudioStreamWAV
var _pool: Array[AudioStreamPlayer] = []
var _loops := {}                    # name -> AudioStreamPlayer
var _music: AudioStreamPlayer
var _track := -1
var _track_time := 0.0
var _track_length := 0.0
var _music_started := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 20261207
	for bus_name in ["Music", "SFX"]:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")
	_build_effects()
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	for loop_name in ["pour", "roar", "pump"]:
		var lp := AudioStreamPlayer.new()
		lp.bus = "SFX"
		lp.stream = _sfx[loop_name]
		lp.volume_db = -80.0
		add_child(lp)
		_loops[loop_name] = lp
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	_music.finished.connect(_on_track_finished)
	apply_volumes()
	# Browsers keep audio suspended until the first click or key press, so
	# on the web the playlist starts on that first input instead of now.
	if not OS.has_feature("web"):
		_next_track()


func _input(event: InputEvent) -> void:
	if _music_started:
		return
	if (event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch) and event.is_pressed():
		_next_track()


func _process(delta: float) -> void:
	# The web export plays music as a one-shot sample that ignores the loop
	# flag, so the playlist advances on its own clock as well as on the
	# `finished` signal. Whichever fires first wins.
	if _music_started:
		_track_time += delta
		if _track_length > 0.0 and _track_time > _track_length + 1.0:
			_next_track()


func _on_track_finished() -> void:
	if _track_time > 5.0:
		_next_track()


func _next_track() -> void:
	_music_started = true
	_track = (_track + 1) % PLAYLIST.size()
	_track_time = 0.0
	var path: String = PLAYLIST[_track]
	if not ResourceLoader.exists(path):
		_track_length = 0.0
		return
	var stream: AudioStream = load(path)
	_track_length = stream.get_length()
	_music.stream = stream
	_music.play()


func apply_volumes() -> void:
	_set_bus("Music", Save.music_volume * 0.55)
	_set_bus("SFX", Save.sfx_volume)


func _set_bus(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.001)))


## Plays a one-shot effect. `pitch_jitter` keeps repeated hits from sounding
## machine-identical.
func play(effect: String, volume: float = 1.0, pitch_jitter: float = 0.06) -> void:
	if not _sfx.has(effect):
		return
	for p in _pool:
		if not p.playing:
			p.stream = _sfx[effect]
			p.volume_db = linear_to_db(clampf(volume, 0.01, 1.5))
			p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
			p.play()
			return


## Sets the level of a looping effect (0 stops it). Called every frame by
## stations, so pours and burners follow the controls continuously.
func loop_level(effect: String, level: float, pitch: float = 1.0) -> void:
	var p: AudioStreamPlayer = _loops.get(effect)
	if p == null:
		return
	if level <= 0.01:
		if p.playing:
			p.stop()
		return
	p.volume_db = linear_to_db(clampf(level, 0.01, 1.0))
	p.pitch_scale = pitch
	if not p.playing:
		p.play()


func stop_loops() -> void:
	for p in _loops.values():
		p.stop()


# --- synthesis -------------------------------------------------------------

func _build_effects() -> void:
	# UI: short wooden ticks.
	_sfx["hover"] = _wav(_tone(1450.0, 0.035, 90.0, 0.12))
	_sfx["click"] = _wav(_mix(_tone(820.0, 0.07, 55.0, 0.3), _noise(0.03, 0.5, 120.0, 0.2)))
	_sfx["tick"] = _wav(_tone(660.0, 0.09, 40.0, 0.3))
	_sfx["go"] = _wav(_tone(990.0, 0.22, 16.0, 0.3))
	# Feedback: a brass bell for success, a dull knock for mistakes.
	_sfx["good"] = _wav(_mix(_tone(1318.0, 0.5, 9.0, 0.22), _tone(1976.0, 0.4, 12.0, 0.1)))
	_sfx["pick"] = _wav(_mix(_tone(1100.0, 0.08, 50.0, 0.22), _noise(0.04, 0.6, 90.0, 0.15)))
	_sfx["bad"] = _wav(_mix(_tone(92.0, 0.22, 18.0, 0.6), _noise(0.08, 0.15, 40.0, 0.3)))
	_sfx["fanfare"] = _wav(_sequence([784.0, 988.0, 1175.0, 1568.0], 0.11, 0.5))
	# Coffee: first crack is a sharp dry pop; steam is a long filtered hiss.
	_sfx["crack"] = _wav(_noise(0.045, 0.85, 110.0, 0.7))
	_sfx["hiss"] = _wav(_noise(0.9, 0.9, 3.5, 0.3))
	_sfx["drop"] = _wav(_rattle(0.8, 0.5))
	# Loops: pouring liquid, burner roar, pump hum.
	_sfx["pour"] = _wav(_loopable(_noise(1.6, 0.22, 0.0, 0.35)), true)
	_sfx["roar"] = _wav(_loopable(_noise(1.6, 0.05, 0.0, 0.9)), true)
	_sfx["pump"] = _wav(_loopable(_hum(1.6, 100.0, 0.25)), true)


func _tone(freq: float, dur: float, decay: float, vol: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var attack := minf(1.0, t / 0.004)
		out[i] = sin(TAU * freq * t) * exp(-decay * t) * vol * attack
	return out


## White noise through a one-pole low-pass. `bright` 0..1 sets the cutoff.
func _noise(dur: float, bright: float, decay: float, vol: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		var t := float(i) / RATE
		y += (_rng.randf_range(-1.0, 1.0) - y) * bright
		out[i] = y * exp(-decay * t) * vol
	return out


func _hum(dur: float, freq: float, vol: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		out[i] = (sin(TAU * freq * t) + 0.5 * sin(TAU * freq * 2.0 * t) + 0.25 * sin(TAU * freq * 3.0 * t)) * vol * 0.5
	return out


## Many small knocks: beans falling into the cooling tray.
func _rattle(dur: float, vol: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for k in 46:
		var start := int(_rng.randf() * _rng.randf() * (n - 900))
		var amp := _rng.randf_range(0.3, 1.0) * vol
		var y := 0.0
		for i in 800:
			y += (_rng.randf_range(-1.0, 1.0) - y) * 0.5
			out[start + i] += y * exp(-float(i) / 90.0) * amp
	return out


func _sequence(freqs: Array, step: float, vol: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int((freqs.size() * step + 0.5) * RATE))
	for k in freqs.size():
		var note := _tone(freqs[k], 0.5, 8.0, vol * 0.5)
		var offset := int(k * step * RATE)
		for i in note.size():
			out[offset + i] += note[i]
	return out


func _mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(maxi(a.size(), b.size()))
	for i in a.size():
		out[i] += a[i]
	for i in b.size():
		out[i] += b[i]
	return out


## Cross-fades the tail into the head so a loop has no click at the seam.
func _loopable(s: PackedFloat32Array) -> PackedFloat32Array:
	var fade := int(0.15 * RATE)
	var n := s.size() - fade
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = s[i]
	for i in fade:
		var k := float(i) / fade
		out[i] = s[i] * k + s[n + i] * (1.0 - k)
	return out


func _wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav
