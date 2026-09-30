class_name VoiceSpeaker
extends AudioStreamPlayer3D
## Plays one remote player's voice at their mover. Decoded mono samples are
## pushed into an AudioStreamGenerator. Loudness is set from outside every
## frame (VoiceMath.proximity_gain): the engine's own distance attenuation is
## off, the 3D position is kept for left/right panning.

const RATE: float = 16000.0
## Seconds buffered before playback starts, to ride over packet jitter.
const BUFFER: float = 0.25

var peer_id: int = 0
var mover: MoverState
## 0..1 proximity gain for the local listener.
var gain: float = 0.0
## Recent loudness of what this speaker said (0..1), for the talk indicator.
var level: float = 0.0
## When this speaker last sent over the radio (ms), see on_radio().
var radio_ms: int = -100000

var _playback: AudioStreamGeneratorPlayback


func _init() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = BUFFER * 2.0
	stream = gen
	bus = &"Voice"
	attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	max_distance = 0.0
	panning_strength = 0.6
	unit_size = 100.0


## Talking over the radio right now (a radio packet in the last 0.4 s).
func on_radio() -> bool:
	return Time.get_ticks_msec() - radio_ms < 400


func push_samples(samples: PackedFloat32Array) -> void:
	if not playing:
		play()
		_playback = get_stream_playback() as AudioStreamGeneratorPlayback
	if _playback == null:
		return
	level = maxf(level * 0.5, VoiceMath.rms(samples) * 4.0)
	var frames := PackedVector2Array()
	var room: int = mini(samples.size(), _playback.get_frames_available())
	frames.resize(room)
	for i: int in room:
		frames[i] = Vector2(samples[i], samples[i])
	_playback.push_buffer(frames)


func _process(delta: float) -> void:
	if mover != null:
		global_position = View3D.world(mover.pos + Vector2(0.0, -40.0), mover.lane)
	volume_db = linear_to_db(maxf(gain, 0.0001)) if gain > 0.0 else -80.0
	level = maxf(0.0, level - delta * 2.0)
