extends SceneTree
## Writes the placeholder music layers and house ambiences as seamless WAV
## loops (synthesized here, so no license to track; replace them with real
## tracks later, same file names):
##   assets/audio/music/pad.wav      quiet: a slow minor chord that breathes
##   assets/audio/music/pulse.wav    noise 70+: a heartbeat bass
##   assets/audio/music/chase.wav    a monster is awake: kick, hats, bass riff
##   assets/audio/ambience/wind.wav, clock.wav, rain.wav, crickets.wav
## Run: godot --headless --path . -s res://tools/gen_music.gd, then --import
## (the tool also marks the .import files as forward loops).

const RATE: int = 22050
const MUSIC_LEN: float = 8.0
const AMB_LEN: float = 10.0

var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_rng.seed = 1234
	DirAccess.make_dir_recursive_absolute("res://assets/audio/music")
	DirAccess.make_dir_recursive_absolute("res://assets/audio/ambience")
	_save(_pad(), "res://assets/audio/music/pad.wav")
	_save(_pulse(), "res://assets/audio/music/pulse.wav")
	_save(_chase(), "res://assets/audio/music/chase.wav")
	_save(_loop(_wind(AMB_LEN + 1.0), 1.0), "res://assets/audio/ambience/wind.wav")
	_save(_clock(), "res://assets/audio/ambience/clock.wav")
	_save(_loop(_rain(AMB_LEN + 1.0), 1.0), "res://assets/audio/ambience/rain.wav")
	_save(_loop(_crickets(AMB_LEN + 1.0), 1.0), "res://assets/audio/ambience/crickets.wav")
	quit()


## A frequency rounded to whole cycles in `length` seconds (the loop is seamless).
func _q(f: float, length: float) -> float:
	return roundf(f * length) / length


func _pad() -> PackedFloat32Array:
	var n: int = int(MUSIC_LEN * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var am: Array[float] = [110.0, 130.81, 164.81, 220.0]
	var fm: Array[float] = [87.31, 130.81, 174.61, 261.63]
	for i: int in n:
		var t: float = float(i) / RATE
		var w: float = cos(PI * t / MUSIC_LEN)
		var w1: float = w * w
		var w2: float = 1.0 - w1
		var s: float = 0.0
		for k: int in am.size():
			s += w1 * _soft(_q(am[k], MUSIC_LEN), t) + w2 * _soft(_q(fm[k], MUSIC_LEN), t)
		# Slow breathing of the whole chord.
		s *= 0.6 + 0.4 * sin(TAU * t / (MUSIC_LEN * 0.5)) * sin(TAU * t / (MUSIC_LEN * 0.5))
		out[i] = s
	return _norm(out, 0.5)


## A soft organ-like tone: a sine with a little second and third harmonic.
func _soft(f: float, t: float) -> float:
	return sin(TAU * f * t) + 0.25 * sin(TAU * 2.0 * f * t) + 0.1 * sin(TAU * 3.0 * f * t)


func _pulse() -> PackedFloat32Array:
	var n: int = int(MUSIC_LEN * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for beat: int in int(MUSIC_LEN):
		_thump(out, float(beat), 1.0, 80.0, 48.0)
		_thump(out, float(beat) + 0.28, 0.6, 70.0, 44.0)
	return _norm(out, 0.8)


## A low drum hit: pitch falling from f0 to f1, fast decay.
func _thump(out: PackedFloat32Array, at: float, vol: float, f0: float, f1: float) -> void:
	var start: int = int(at * RATE)
	var length: int = int(0.4 * RATE)
	var phase: float = 0.0
	for j: int in length:
		var i: int = (start + j) % out.size()
		var t: float = float(j) / RATE
		var f: float = f1 + (f0 - f1) * exp(-t * 25.0)
		phase += TAU * f / RATE
		out[i] += sin(phase) * vol * exp(-t * 9.0)


func _chase() -> PackedFloat32Array:
	var n: int = int(MUSIC_LEN * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var beat: float = MUSIC_LEN / 18.0
	var riff: Array[float] = [55.0, 55.0, 65.41, 55.0, 82.41, 55.0, 73.42, 61.74]
	for b: int in 18:
		var at: float = b * beat
		_thump(out, at, 1.0, 130.0, 45.0)
		_hat(out, at + beat * 0.5, 0.25)
		for half: int in 2:
			var note: float = riff[(b * 2 + half) % riff.size()]
			_saw_note(out, at + half * beat * 0.5, beat * 0.45, note, 0.35)
	return _norm(out, 0.8)


func _hat(out: PackedFloat32Array, at: float, vol: float) -> void:
	var start: int = int(at * RATE)
	var prev: float = 0.0
	for j: int in int(0.05 * RATE):
		var i: int = (start + j) % out.size()
		var x: float = _rng.randf_range(-1.0, 1.0)
		var hp: float = x - prev
		prev = x
		out[i] += hp * vol * exp(-float(j) / RATE * 60.0)


func _saw_note(out: PackedFloat32Array, at: float, dur: float, f: float, vol: float) -> void:
	var start: int = int(at * RATE)
	var lp: float = 0.0
	for j: int in int(dur * RATE):
		var i: int = (start + j) % out.size()
		var t: float = float(j) / RATE
		var saw: float = 2.0 * fmod(f * t, 1.0) - 1.0
		lp += (saw - lp) * 0.12
		out[i] += lp * vol * minf(1.0, t * 200.0) * exp(-t * 4.0)


func _wind(length: float) -> PackedFloat32Array:
	var n: int = int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var brown: float = 0.0
	var lp: float = 0.0
	for i: int in n:
		var t: float = float(i) / RATE
		brown = clampf(brown + _rng.randf_range(-0.02, 0.02), -1.0, 1.0) * 0.999
		var gust: float = 0.5 + 0.5 * sin(TAU * t / 5.0) * sin(TAU * t / 3.3)
		lp += (brown - lp) * (0.02 + 0.06 * gust)
		out[i] = lp * (0.4 + 0.6 * gust)
	return _norm(out, 0.5)


func _clock() -> PackedFloat32Array:
	var n: int = int(AMB_LEN * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for k: int in int(AMB_LEN):
		var f: float = 2100.0 if k % 2 == 0 else 1650.0
		var start: int = int(k * RATE)
		for j: int in int(0.04 * RATE):
			var t: float = float(j) / RATE
			out[start + j] += (sin(TAU * f * t) * 0.6 + _rng.randf_range(-0.4, 0.4)) * exp(-t * 140.0)
	return _norm(out, 0.5)


func _rain(length: float) -> PackedFloat32Array:
	var n: int = int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp: float = 0.0
	for i: int in n:
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * 0.35
		out[i] = lp * 0.35
	# Drops on the roof.
	for d: int in int(length * 25.0):
		var start: int = _rng.randi_range(0, n - 400)
		var f: float = _rng.randf_range(900.0, 2400.0)
		for j: int in 300:
			var t: float = float(j) / RATE
			out[start + j] += sin(TAU * f * t) * 0.25 * exp(-t * 400.0)
	return _norm(out, 0.5)


func _crickets(length: float) -> PackedFloat32Array:
	var n: int = int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var at: float = 0.2
	while at < length - 0.5:
		var f: float = _rng.randf_range(4200.0, 4800.0)
		for c: int in 3:
			var start: int = int((at + c * 0.07) * RATE)
			for j: int in int(0.045 * RATE):
				var t: float = float(j) / RATE
				out[start + j] += sin(TAU * f * t) * sin(PI * t / 0.045) * 0.3
		at += _rng.randf_range(0.6, 1.6)
	return _norm(out, 0.4)


## Makes a seamless loop of a buffer `fade` seconds longer than the loop:
## its tail is crossfaded into its head.
func _loop(buf: PackedFloat32Array, fade: float) -> PackedFloat32Array:
	var f: int = int(fade * RATE)
	var n: int = buf.size() - f
	var out := buf.slice(0, n)
	for j: int in f:
		var k: float = float(j) / f
		out[j] = buf[j] * k + buf[n + j] * (1.0 - k)
	return out


func _norm(buf: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m: float = 0.0001
	for x: float in buf:
		m = maxf(m, absf(x))
	for i: int in buf.size():
		buf[i] = buf[i] / m * peak
	return buf


func _save(buf: PackedFloat32Array, path: String) -> void:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i: int in buf.size():
		bytes.encode_s16(i * 2, clampi(roundi(buf[i] * 32767.0), -32768, 32767))
	wav.data = bytes
	wav.save_to_wav(ProjectSettings.globalize_path(path))
	# Loop forward when imported.
	var imp: String = ProjectSettings.globalize_path(path + ".import")
	if FileAccess.file_exists(imp):
		var text: String = FileAccess.get_file_as_string(imp)
		text = text.replace("edit/loop_mode=0", "edit/loop_mode=2").replace("edit/loop_mode=1", "edit/loop_mode=2")
		var f := FileAccess.open(imp, FileAccess.WRITE)
		f.store_string(text)
		f.close()
	print("%s: %.1f s" % [path, buf.size() / float(RATE)])
