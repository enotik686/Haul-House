extends TestCase
## Proximity voice math and the fallback codec.


func test_same_room_fades_with_distance() -> void:
	var g_near: float = VoiceMath.proximity_gain(Vector2.ZERO, Vector2(100, 0), 2, 2, 150.0, 900.0)
	var g_mid: float = VoiceMath.proximity_gain(Vector2.ZERO, Vector2(500, 0), 2, 2, 150.0, 900.0)
	var g_far: float = VoiceMath.proximity_gain(Vector2.ZERO, Vector2(950, 0), 2, 2, 150.0, 900.0)
	assert_near(g_near, 1.0)
	assert_true(g_mid > 0.0 and g_mid < 1.0, "fades in between, %f" % g_mid)
	assert_near(g_far, 0.0)


func test_other_room_is_silent() -> void:
	assert_near(VoiceMath.proximity_gain(Vector2.ZERO, Vector2(10, 0), 1, 2, 150.0, 900.0), 0.0,
		0.0001, "a wall between you: nobody hears the shouting")
	assert_near(VoiceMath.proximity_gain(Vector2.ZERO, Vector2(10, 0), -1, -1, 150.0, 900.0), 1.0,
		0.0001, "both outside count as one space")


func test_resample_to_voice_rate() -> void:
	var frames := PackedVector2Array()
	for i: int in 480:
		var s: float = sin(TAU * 440.0 * i / 48000.0)
		frames.append(Vector2(s, s))
	var mono: PackedFloat32Array = VoiceMath.to_mono_rate(frames, 48000.0, 16000.0)
	assert_eq(mono.size(), 160, "10 ms at 16 kHz")
	assert_near(VoiceMath.rms(mono), sqrt(0.5), 0.02, "sine keeps its level")


func test_mulaw_roundtrip() -> void:
	var samples := PackedFloat32Array()
	for i: int in 1600:
		samples.append(0.6 * sin(TAU * 300.0 * i / 16000.0))
	var bytes: PackedByteArray = VoiceMath.mulaw_encode(samples)
	assert_eq(bytes.size(), samples.size(), "one byte per sample")
	var back: PackedFloat32Array = VoiceMath.mulaw_decode(bytes)
	var err: float = 0.0
	for i: int in samples.size():
		err = maxf(err, absf(back[i] - samples[i]))
	assert_true(err < 0.03, "speech-grade error, max %f" % err)
	assert_near(VoiceMath.mulaw_decode(VoiceMath.mulaw_encode(PackedFloat32Array([0.0])))[0], 0.0, 0.01, "silence stays silent")


func test_pcm16_decode() -> void:
	var bytes := PackedByteArray()
	bytes.resize(4)
	bytes.encode_s16(0, 16384)
	bytes.encode_s16(2, -32768)
	var f: PackedFloat32Array = VoiceMath.pcm16_to_float(bytes)
	assert_near(f[0], 0.5)
	assert_near(f[1], -1.0)


func test_neighbour_room_is_muffled_not_silent() -> void:
	var same: float = VoiceMath.proximity_gain(Vector2.ZERO, Vector2(200, 0), 1, 1, 150.0, 900.0)
	var wall: float = VoiceMath.proximity_gain(Vector2.ZERO, Vector2(200, 0), 1, 2, 150.0, 900.0, true, 0.35)
	var far: float = VoiceMath.proximity_gain(Vector2.ZERO, Vector2(200, 0), 1, 3, 150.0, 900.0, false, 0.35)
	assert_near(wall, same * 0.35, 0.001, "through one wall at the wall share")
	assert_near(far, 0.0, 0.001, "two rooms away: silence")
