class_name Sfx
extends RefCounted
## Sound effects: recorded ones from the SoundBank (Kenney CC0, see
## tools/gen_sound_bank.gd) and, for names without a recording, placeholders
## synthesized at runtime: short tones with envelopes and filtered noise
## bursts, rendered once into AudioStreamWAV and cached. The design rule: a
## sound is as loud as the noise it adds, so a bad mistake is never quiet.

const RATE: int = 22050
const BANK_PATH: String = "res://resources/audio/sound_bank.tres"

static var _cache: Dictionary[StringName, AudioStreamWAV] = {}
static var _bank: SoundBank


## The recorded sounds (resources/audio/sound_bank.tres), loaded once.
static func bank() -> SoundBank:
	if _bank == null and ResourceLoader.exists(BANK_PATH):
		_bank = load(BANK_PATH)
	return _bank


## The stream for a named effect (built on first use).
static func stream(name: StringName) -> AudioStreamWAV:
	if _cache.has(name):
		return _cache[name]
	var s: PackedFloat32Array
	match name:
		&"thud":
			s = _mix([_tone(130.0, 42.0, 0.28, 0.9, &"sine"), _noise(0.14, 0.35, 0.08)])
		&"scrape":
			s = _noise(0.3, 0.25, 0.6)
		&"creak":
			s = _mix([_tone(190.0, 140.0, 0.9, 0.25, &"saw"), _tone(96.0, 88.0, 0.9, 0.3, &"triangle")])
		&"chime":
			s = _mix([_tone(523.0, 523.0, 1.4, 0.4, &"sine"), _tone(1046.0, 1046.0, 1.0, 0.15, &"sine")])
		&"spill":
			s = _noise(0.35, 0.3, 0.3)
		&"grab":
			s = _tone(340.0, 300.0, 0.06, 0.25, &"square")
		&"deliver":
			s = _concat(_tone(660.0, 660.0, 0.14, 0.5, &"triangle"), _tone(880.0, 880.0, 0.2, 0.5, &"triangle"))
		&"wake":
			s = _mix([_tone(62.0, 40.0, 1.6, 0.9, &"saw"), _noise(0.9, 0.3, 0.05)])
		&"leave":
			s = _tone(210.0, 110.0, 0.7, 0.4, &"sine")
		&"catch":
			s = _mix([_tone(320.0, 70.0, 0.55, 0.6, &"square"), _noise(0.25, 0.5, 0.2)])
		&"tune":
			# A wobbly little waltz on a detuned fiddle.
			s = _concat(_concat(_tone(392.0, 380.0, 0.35, 0.35, &"saw"), _tone(466.0, 450.0, 0.35, 0.35, &"saw")),
				_concat(_tone(370.0, 360.0, 0.35, 0.35, &"saw"), _tone(311.0, 300.0, 0.7, 0.35, &"saw")))
		&"dash":
			s = _mix([_noise(0.45, 0.45, 0.5), _tone(90.0, 220.0, 0.45, 0.4, &"saw")])
		&"trip":
			s = _mix([_tone(160.0, 60.0, 0.22, 0.6, &"sine"), _noise(0.12, 0.3, 0.1)])
		&"sad":
			# The sad trombone: an empty van leaves at dawn.
			s = _concat(_concat(_tone(233.0, 226.0, 0.42, 0.45, &"saw"), _tone(220.0, 213.0, 0.42, 0.45, &"saw")),
				_concat(_tone(208.0, 201.0, 0.42, 0.45, &"saw"), _tone(196.0, 170.0, 1.1, 0.45, &"saw")))
		&"whoosh":
			s = _mix([_noise(0.45, 0.4, 0.5), _tone(300.0, 120.0, 0.45, 0.2, &"sine")])
		&"whisper":
			# Breathy noise shaped like two syllables.
			s = _concat(_noise(0.25, 0.3, 0.7), _noise(0.4, 0.25, 0.6))
		&"meow":
			s = _concat(_tone(520.0, 760.0, 0.18, 0.35, &"triangle"), _tone(760.0, 430.0, 0.4, 0.35, &"triangle"))
		&"hum":
			# A little tune hummed under the breath.
			s = _concat(_concat(_tone(330.0, 330.0, 0.3, 0.2, &"sine"), _tone(392.0, 392.0, 0.3, 0.2, &"sine")), _tone(349.0, 340.0, 0.5, 0.2, &"sine"))
		&"giggle":
			s = _concat(_concat(_tone(880.0, 990.0, 0.09, 0.3, &"triangle"), _tone(990.0, 880.0, 0.09, 0.3, &"triangle")), _concat(_tone(880.0, 990.0, 0.09, 0.3, &"triangle"), _tone(1040.0, 780.0, 0.2, 0.3, &"triangle")))
		&"buzz":
			# Crackling wires before the fuses blow: a mains hum with sparks.
			s = _mix([_tone(100.0, 100.0, 1.2, 0.3, &"saw"), _noise(1.2, 0.2, 0.9)])
		&"breaker":
			# The fuses pop and everything winds down.
			s = _concat(_mix([_noise(0.08, 0.9, 0.8), _tone(900.0, 200.0, 0.08, 0.5, &"square")]), _tone(100.0, 30.0, 0.8, 0.35, &"saw"))
		&"power_on":
			# The lever clunks up, the house hums back to life.
			s = _concat(_mix([_tone(140.0, 60.0, 0.1, 0.8, &"square"), _noise(0.06, 0.4, 0.3)]), _tone(50.0, 100.0, 0.6, 0.25, &"saw"))
		&"growl":
			# A low snarl rising: it noticed you.
			s = _mix([_tone(70.0, 110.0, 0.9, 0.7, &"saw"), _noise(0.9, 0.35, 0.1)])
		&"sniff":
			# A wet snuffling: it is checking your hiding spot.
			s = _concat(_concat(_noise(0.18, 0.4, 0.35), _noise(0.14, 0.3, 0.4)), _concat(_noise(0.2, 0.45, 0.3), _noise(0.3, 0.3, 0.35)))
		&"stomp":
			# A heavy, soft footfall.
			s = _mix([_tone(60.0, 35.0, 0.18, 0.8, &"sine"), _noise(0.08, 0.3, 0.05)])
		&"horn":
			# A cheerful two-tone van horn, too loud for a sleeping house.
			s = _concat(_mix([_tone(415.0, 415.0, 0.35, 0.5, &"square"), _tone(523.0, 523.0, 0.35, 0.3, &"square")]), _mix([_tone(415.0, 415.0, 0.5, 0.5, &"square"), _tone(523.0, 523.0, 0.5, 0.3, &"square")]))
		&"ping":
			# A bright two-note blip.
			s = _concat(_tone(880.0, 880.0, 0.07, 0.35, &"sine"), _tone(1320.0, 1320.0, 0.12, 0.3, &"sine"))
		&"thunder":
			# A crack, then a long rolling rumble.
			s = _concat(_noise(0.15, 0.9, 0.7), _mix([_noise(2.2, 0.6, 0.04), _tone(45.0, 30.0, 2.2, 0.5, &"sine")]))
		&"heartbeat":
			s = _concat(_tone(58.0, 44.0, 0.12, 0.9, &"sine"), _tone(52.0, 40.0, 0.16, 0.7, &"sine"))
		_:
			s = _tone(440.0, 440.0, 0.1, 0.3, &"sine")
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(s.size() * 2)
	for i: int in s.size():
		bytes.encode_s16(i * 2, clampi(roundi(s[i] * 32767.0), -32768, 32767))
	wav.data = bytes
	_cache[name] = wav
	return wav


## Volume for a sound that added `noise` to the scale: loud mistakes are loud.
static func volume_for_noise(noise: float) -> float:
	return linear_to_db(clampf(0.2 + noise / 40.0, 0.2, 1.0))


## Plays an effect at a 3D position under `parent` (a house), on the SFX bus.
static func play(parent: Node, name: StringName, at: Vector3, volume_db: float = 0.0) -> void:
	if parent == null or not parent.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var p := AudioStreamPlayer3D.new()
	# A recorded sound when the bank has one, else the synthesized placeholder.
	var entry: SoundEntry = bank().find(name) if bank() != null else null
	if entry != null:
		p.stream = entry.streams[randi() % entry.streams.size()]
		p.volume_db = volume_db + entry.volume_db
		p.pitch_scale = 1.0 + randf_range(-entry.pitch_jitter, entry.pitch_jitter)
	else:
		p.stream = stream(name)
		p.volume_db = volume_db
	p.position = at
	p.bus = &"SFX"
	p.unit_size = 6.0
	p.max_distance = 30.0
	p.finished.connect(p.queue_free)
	parent.add_child(p)
	p.play()


# --- synthesis ------------------------------------------------------------


## Tone gliding exponentially from f0 to f1 with a fast attack, exponential decay.
static func _tone(f0: float, f1: float, dur: float, vol: float, wave: StringName) -> PackedFloat32Array:
	var n: int = int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	for i: int in n:
		var t: float = float(i) / n
		var f: float = f0 * pow(f1 / f0, t)
		phase = fmod(phase + f / RATE, 1.0)
		var v: float
		match wave:
			&"square":
				v = 1.0 if phase < 0.5 else -1.0
			&"saw":
				v = phase * 2.0 - 1.0
			&"triangle":
				v = 1.0 - absf(phase * 4.0 - 2.0)
			_:
				v = sin(phase * TAU)
		var env: float = minf(1.0, t * 50.0) * exp(-4.0 * t)
		out[i] = v * env * vol
	return out


## White noise through a one-pole low-pass (`bright` 0..1), decaying.
static func _noise(dur: float, vol: float, bright: float) -> PackedFloat32Array:
	var n: int = int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var y: float = 0.0
	var a: float = clampf(bright, 0.01, 1.0)
	for i: int in n:
		var t: float = float(i) / n
		y += a * (rng.randf_range(-1.0, 1.0) - y)
		out[i] = y * vol * (1.0 - t) * minf(1.0, t * 80.0) * 2.0
	return out


static func _mix(parts: Array) -> PackedFloat32Array:
	var n: int = 0
	for p: PackedFloat32Array in parts:
		n = maxi(n, p.size())
	var out := PackedFloat32Array()
	out.resize(n)
	for p: PackedFloat32Array in parts:
		for i: int in p.size():
			out[i] += p[i]
	for i: int in n:
		out[i] = clampf(out[i], -1.0, 1.0)
	return out


static func _concat(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var out := a.duplicate()
	out.append_array(b)
	return out
