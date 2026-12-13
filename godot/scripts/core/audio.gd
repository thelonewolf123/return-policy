extends Node
## All sound is synthesised at boot: no audio files ship with the game.
## SFX are short procedural sweeps; music is a looping chord bed per track.

const MIX := 22050.0
const SFX_2D := 14
const SFX_3D := 18

var _sfx := {}
var _music := {}
var _pool2d: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _rng := RandomNumberGenerator.new()
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_name := ""
var _music_tween: Tween

var music_volume := 0.55
var sfx_volume := 0.9


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 90210
	_setup_buses()
	_build_sfx()
	_music_a = _new_music_player()
	_music_b = _new_music_player()
	for i in SFX_2D:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool2d.append(p)
	for i in SFX_3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "SFX"
		p3.unit_size = 14.0
		p3.max_distance = 70.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		_pool3d.append(p3)


func _setup_buses() -> void:
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) != -1:
			continue
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")


func _new_music_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Music"
	p.volume_db = -60.0
	add_child(p)
	return p


# --- synthesis ------------------------------------------------------------

func _tone(dur: float, f0: float, f1: float, kind: String, noise_amt: float,
		attack: float, release: float, vol: float, curve: float = 1.6) -> PackedFloat32Array:
	var n := int(maxf(dur, 0.01) * MIX)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / MIX
		var f := lerpf(f0, f1, t / maxf(dur, 0.001))
		phase += TAU * f / MIX
		var s := 0.0
		match kind:
			"sin":
				s = sin(phase)
			"saw":
				s = 2.0 * (phase / TAU - floor(phase / TAU + 0.5))
			"square":
				s = 1.0 if sin(phase) >= 0.0 else -1.0
			"tri":
				s = 2.0 * absf(2.0 * (phase / TAU - floor(phase / TAU + 0.5))) - 1.0
			_:
				s = _rng.randf_range(-1.0, 1.0)
		var nz := _rng.randf_range(-1.0, 1.0)
		var env := 1.0
		if t < attack:
			env = t / maxf(attack, 0.001)
		else:
			env = pow(clampf(1.0 - (t - attack) / maxf(dur - attack, 0.001), 0.0, 1.0), curve)
		out[i] = (s * (1.0 - noise_amt) + nz * noise_amt) * env * vol
	return out


func _mix_into(dst: PackedFloat32Array, src: PackedFloat32Array, at: float, gain: float = 1.0) -> void:
	var start := int(at * MIX)
	for i in src.size():
		var j := start + i
		if j >= dst.size():
			break
		dst[j] += src[i] * gain


func _silence(dur: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(int(dur * MIX))
	return a


func _to_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(MIX)
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


func _to_wav_stereo(left: PackedFloat32Array, right: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var n := mini(left.size(), right.size())
	var bytes := PackedByteArray()
	bytes.resize(n * 4)
	for i in n:
		bytes.encode_s16(i * 4, int(clampf(left[i], -1.0, 1.0) * 32767.0))
		bytes.encode_s16(i * 4 + 2, int(clampf(right[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(MIX)
	w.stereo = true
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	return w


func _build_sfx() -> void:
	_sfx["hit"] = _to_wav(_tone(0.12, 260.0, 90.0, "saw", 0.45, 0.004, 0.0, 0.8))
	_sfx["heavy"] = _to_wav(_tone(0.24, 160.0, 45.0, "saw", 0.6, 0.005, 0.0, 0.9))
	# Kai is a mage: no blade sounds. Staff whooshes, casts and the void hum.
	_sfx["claw"] = _to_wav(_tone(0.14, 520.0, 180.0, "noise", 0.9, 0.004, 0.0, 0.45))
	_sfx["staff_whoosh"] = _to_wav(_mix_pair(
		_tone(0.26, 380.0, 1500.0, "noise", 1.0, 0.06, 0.0, 0.32, 2.2),
		_tone(0.26, 220.0, 520.0, "sin", 0.0, 0.05, 0.0, 0.16, 2.0)))
	_sfx["cast"] = _to_wav(_mix_pair(
		_tone(0.34, 640.0, 1280.0, "sin", 0.0, 0.006, 0.0, 0.32, 2.4),
		_mix_pair(_tone(0.30, 960.0, 1920.0, "tri", 0.0, 0.01, 0.0, 0.16, 2.6),
			_tone(0.22, 2400.0, 900.0, "noise", 1.0, 0.004, 0.0, 0.16, 2.0))))
	_sfx["cast_big"] = _to_wav(_mix_pair(
		_tone(0.9, 110.0, 55.0, "saw", 0.2, 0.02, 0.0, 0.55, 1.6),
		_mix_pair(_tone(0.7, 520.0, 1560.0, "sin", 0.0, 0.01, 0.0, 0.3, 2.0),
			_tone(0.5, 3000.0, 600.0, "noise", 1.0, 0.003, 0.0, 0.3, 2.2))))
	_sfx["charge"] = _to_wav(_mix_pair(
		_tone(1.4, 90.0, 260.0, "saw", 0.25, 0.4, 0.0, 0.42, 0.6),
		_tone(1.4, 300.0, 1200.0, "sin", 0.0, 0.5, 0.0, 0.2, 0.5)))
	_sfx["select"] = _to_wav(_mix_pair(
		_tone(0.12, 880.0, 1320.0, "sin", 0.0, 0.003, 0.0, 0.32, 2.0),
		_tone(0.16, 1320.0, 1760.0, "tri", 0.0, 0.02, 0.0, 0.14, 2.0)))
	_sfx["spell_impact"] = _to_wav(_mix_pair(
		_tone(0.22, 420.0, 120.0, "tri", 0.2, 0.002, 0.0, 0.5, 2.0),
		_tone(0.18, 2600.0, 700.0, "noise", 1.0, 0.002, 0.0, 0.3, 2.4)))
	_sfx["void"] = _to_wav(_mix_pair(
		_tone(2.6, 48.0, 34.0, "saw", 0.35, 0.5, 0.0, 0.8, 0.7),
		_mix_pair(_tone(2.6, 72.0, 51.0, "sin", 0.0, 0.6, 0.0, 0.6, 0.8),
			_tone(2.6, 900.0, 300.0, "noise", 1.0, 0.8, 0.0, 0.22, 0.9))))
	_sfx["collapse"] = _to_wav(_mix_pair(
		_tone(1.6, 160.0, 24.0, "saw", 0.6, 0.01, 0.0, 1.0, 1.2),
		_tone(1.2, 1800.0, 200.0, "noise", 1.0, 0.002, 0.0, 0.6, 1.8)))
	_sfx["crumble"] = _to_wav(_mix_pair(
		_tone(0.8, 140.0, 50.0, "noise", 0.85, 0.01, 0.0, 0.7, 1.4),
		_tone(0.5, 90.0, 45.0, "sin", 0.1, 0.01, 0.0, 0.5, 1.6)))
	_sfx["timber"] = _to_wav(_mix_pair(
		_tone(0.9, 240.0, 70.0, "noise", 0.7, 0.03, 0.0, 0.55, 1.2),
		_tone(0.4, 600.0, 160.0, "saw", 0.5, 0.005, 0.0, 0.3, 2.0)))
	_sfx["parry"] = _to_wav(_mix_pair(
		_tone(0.22, 1750.0, 1400.0, "sin", 0.0, 0.002, 0.0, 0.8),
		_tone(0.18, 2600.0, 2200.0, "sin", 0.05, 0.002, 0.0, 0.4)))
	_sfx["dodge"] = _to_wav(_tone(0.2, 1400.0, 240.0, "noise", 1.0, 0.01, 0.0, 0.45))
	_sfx["hurt"] = _to_wav(_tone(0.22, 340.0, 110.0, "square", 0.35, 0.004, 0.0, 0.7))
	_sfx["enemy_hit"] = _to_wav(_tone(0.11, 380.0, 150.0, "tri", 0.3, 0.003, 0.0, 0.75))
	_sfx["enemy_die"] = _to_wav(_tone(0.45, 320.0, 40.0, "saw", 0.5, 0.005, 0.0, 0.7))
	_sfx["thunder"] = _to_wav(_mix_pair(
		_tone(0.8, 140.0, 35.0, "saw", 0.6, 0.01, 0.0, 0.9),
		_tone(0.25, 3200.0, 900.0, "noise", 1.0, 0.001, 0.0, 0.7)))
	_sfx["stone"] = _to_wav(_mix_pair(
		_tone(0.5, 100.0, 40.0, "sin", 0.2, 0.01, 0.0, 0.9),
		_tone(0.35, 600.0, 200.0, "noise", 1.0, 0.02, 0.0, 0.4)))
	_sfx["explosion"] = _to_wav(_tone(0.55, 220.0, 30.0, "noise", 0.9, 0.005, 0.0, 0.9))
	_sfx["roar"] = _to_wav(_mix_pair(
		_tone(1.1, 90.0, 42.0, "saw", 0.25, 0.08, 0.2, 1.0),
		_tone(1.1, 128.0, 60.0, "saw", 0.15, 0.1, 0.3, 0.5)))
	_sfx["shrine"] = _to_wav(_mix_pair(
		_tone(0.9, 520.0, 1100.0, "sin", 0.0, 0.03, 0.2, 0.7),
		_tone(1.2, 780.0, 1560.0, "sin", 0.0, 0.05, 0.3, 0.4)))
	_sfx["ui"] = _to_wav(_tone(0.08, 1000.0, 900.0, "sin", 0.0, 0.002, 0.0, 0.5))
	_sfx["heal"] = _to_wav(_mix_pair(
		_tone(0.7, 620.0, 1240.0, "sin", 0.0, 0.02, 0.2, 0.6),
		_tone(0.7, 930.0, 1860.0, "sin", 0.0, 0.04, 0.3, 0.3)))
	_sfx["boss_hit"] = _to_wav(_tone(0.18, 150.0, 60.0, "saw", 0.4, 0.004, 0.0, 0.9))
	_sfx["step"] = _to_wav(_tone(0.06, 220.0, 120.0, "noise", 1.0, 0.002, 0.0, 0.18))
	_sfx["victory"] = _to_wav(_victory_samples())


func _mix_pair(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var out := a.duplicate()
	if b.size() > out.size():
		out.resize(b.size())
	for i in b.size():
		out[i] += b[i]
	return out


func _victory_samples() -> PackedFloat32Array:
	var out := _silence(1.8)
	var notes := [261.6, 329.6, 392.0, 523.2]
	for i in notes.size():
		_mix_into(out, _tone(1.2, float(notes[i]), float(notes[i]), "sin", 0.0, 0.02, 0.3, 0.35), float(i) * 0.14)
	return out


# --- playback -------------------------------------------------------------

func play(name: String, at: Vector3 = Vector3.INF, pitch_var: float = 0.08) -> void:
	var stream: AudioStream = _sfx.get(name)
	if stream == null:
		return
	if at == Vector3.INF:
		for p in _pool2d:
			if not p.playing:
				p.stream = stream
				p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
				p.volume_db = linear_to_db(sfx_volume)
				p.play()
				return
	else:
		for p in _pool3d:
			if not p.playing:
				p.stream = stream
				p.global_position = at
				p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
				p.volume_db = linear_to_db(sfx_volume)
				p.play()
				return


func play_music(track: String, fade: float = 0.8) -> void:
	if track == _music_name:
		return
	_music_name = track
	if not _music.has(track):
		_music[track] = _make_music(track)
	var stream: AudioStream = _music[track]
	var incoming := _music_b if _music_a.playing else _music_a
	var outgoing := _music_a if incoming == _music_b else _music_b
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	if outgoing.playing:
		_music_tween = create_tween()
		_music_tween.tween_property(outgoing, "volume_db", -60.0, fade * 0.6)
		_music_tween.tween_callback(outgoing.stop)
	incoming.stream = stream
	incoming.volume_db = -60.0
	incoming.play()
	_music_tween = create_tween()
	_music_tween.tween_property(incoming, "volume_db", linear_to_db(music_volume) - 6.0, fade)


func stop_music(fade: float = 0.8) -> void:
	_music_name = ""
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	for p in [_music_a, _music_b]:
		if p.playing:
			_music_tween = create_tween()
			_music_tween.tween_property(p, "volume_db", -60.0, fade)
			_music_tween.tween_callback(p.stop)


func _make_music(track: String) -> AudioStreamWAV:
	# Four chords, 3.2 s each; lead plucks and a soft kick.
	var field_chords := [
		[110.0, 164.8, 220.0, 261.6],
		[87.3, 130.8, 174.6, 220.0],
		[130.8, 196.0, 261.6, 329.6],
		[98.0, 146.8, 196.0, 246.9],
	]
	var battle_chords := [
		[98.0, 146.8, 196.0, 246.9],
		[110.0, 164.8, 220.0, 277.2],
		[87.3, 130.8, 174.6, 220.0],
		[123.5, 185.0, 246.9, 311.1],
	]
	var boss_chords := [
		[73.4, 110.0, 146.8, 174.6],
		[87.3, 130.8, 174.6, 220.0],
		[65.4, 98.0, 130.8, 164.8],
		[82.4, 123.5, 164.8, 207.7],
	]
	var chords: Array = field_chords
	if track == "battle":
		chords = battle_chords
	elif track == "boss":
		chords = boss_chords
	var chord_len := 3.2
	var total := chord_len * chords.size()
	var left := _silence(total)
	var right := _silence(total)
	var beat := 0.4 if track == "boss" else (0.55 if track == "battle" else 0.8)
	var t := 0.0
	var ci := 0
	var step := 0
	while t < total - 0.05:
		var chord: Array = chords[ci % chords.size()]
		# pad
		for k in chord.size():
			var f := float(chord[k])
			var pad_l := _tone(chord_len * 0.98, f, f, "sin", 0.0, 0.35, 0.6, 0.09)
			_mix_into(left, pad_l, t, 1.0)
			var pad_r := _tone(chord_len * 0.98, f * 1.003, f * 1.003, "sin", 0.0, 0.4, 0.6, 0.09)
			_mix_into(right, pad_r, t, 1.0)
		# pluck sequence: two notes per beat
		var note := float(chord[(step / 2) % chord.size()]) * (2.0 if step % 4 == 2 else 1.0)
		var pluck := _tone(0.36, note * 2.0, note * 2.0, "tri", 0.0, 0.004, 0.0, 0.10, 2.6)
		_mix_into(left, pluck, t, 1.0)
		_mix_into(right, pluck, t + 0.012, 0.8)
		# kick
		if track == "boss" or track == "battle" or step % 2 == 0:
			_mix_into(left, _tone(0.12, 70.0, 40.0, "sin", 0.0, 0.002, 0.0, 0.16, 2.0), t)
			_mix_into(right, _tone(0.12, 70.0, 40.0, "sin", 0.0, 0.002, 0.0, 0.16, 2.0), t)
		t += beat
		step += 1
		if step % int(round(chord_len / beat)) == 0:
			ci += 1
	# Soft limiter.
	for i in left.size():
		left[i] = clampf(left[i], -0.9, 0.9)
		right[i] = clampf(right[i], -0.9, 0.9)
	return _to_wav_stereo(left, right, true)
