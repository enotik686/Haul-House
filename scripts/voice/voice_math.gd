class_name VoiceMath
extends RefCounted
## Pure helpers for proximity voice: how loud a speaker is for a listener,
## resampling mic frames to the voice rate, and a tiny mu-law codec used when
## Steam Voice is not available (local tests, non-Steam builds).


## 0..1 gain of a speaker for a listener. A neighbouring room (`adjacent`):
## muffled, at wall_gain; rooms further away: silence (the design: you cannot
## hear a friend yelling from across the house). Same room (or both
## outside, room -1): full up to `full_distance`, fading to 0 at `max_distance`.
static func proximity_gain(listener: Vector2, speaker: Vector2, listener_room: int, speaker_room: int,
		full_distance: float, max_distance: float, adjacent: bool = false, wall_gain: float = 0.0) -> float:
	if listener_room != speaker_room:
		# Through one wall (a neighbouring room): muffled and quieter; further: nothing.
		if not adjacent:
			return 0.0
		return wall_gain * proximity_gain(listener, speaker, 0, 0, full_distance, max_distance)
	var d: float = listener.distance_to(speaker)
	if d <= full_distance:
		return 1.0
	if d >= max_distance:
		return 0.0
	var t: float = (d - full_distance) / (max_distance - full_distance)
	return (1.0 - t) * (1.0 - t)


## Stereo frames at `from_rate` -> mono samples at `to_rate` (linear interpolation).
static func to_mono_rate(frames: PackedVector2Array, from_rate: float, to_rate: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if frames.is_empty() or from_rate <= 0.0:
		return out
	var step: float = from_rate / to_rate
	var count: int = floori((frames.size() - 1) / step) + 1
	out.resize(count)
	for i: int in count:
		var pos: float = i * step
		var j: int = floori(pos)
		var k: float = pos - j
		var a: float = (frames[j].x + frames[j].y) * 0.5
		var b: float = a
		if j + 1 < frames.size():
			b = (frames[j + 1].x + frames[j + 1].y) * 0.5
		out[i] = lerpf(a, b, k)
	return out


static func rms(samples: PackedFloat32Array) -> float:
	if samples.is_empty():
		return 0.0
	var sum: float = 0.0
	for s: float in samples:
		sum += s * s
	return sqrt(sum / samples.size())


## G.711-style mu-law: one byte per sample, ~2x smaller than 16-bit PCM and
## good enough for speech.
static func mulaw_encode(samples: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(samples.size())
	const MU: float = 255.0
	for i: int in samples.size():
		var x: float = clampf(samples[i], -1.0, 1.0)
		var y: float = signf(x) * log(1.0 + MU * absf(x)) / log(1.0 + MU)
		out[i] = clampi(roundi((y + 1.0) * 127.5), 0, 255)
	return out


static func mulaw_decode(bytes: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(bytes.size())
	const MU: float = 255.0
	for i: int in bytes.size():
		var y: float = bytes[i] / 127.5 - 1.0
		out[i] = signf(y) * (pow(1.0 + MU, absf(y)) - 1.0) / MU
	return out


## Little-endian signed 16-bit PCM (what Steam Voice decompresses to) -> floats.
static func pcm16_to_float(bytes: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n: int = bytes.size() >> 1
	out.resize(n)
	for i: int in n:
		out[i] = bytes.decode_s16(i * 2) / 32768.0
	return out
