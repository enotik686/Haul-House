extends Node
## Audio helpers: bus volumes and one-shot sounds. Game sounds should match
## their noise contribution, so loud mistakes are never quiet.


func _ready() -> void:
	# Voice playback bus (own volume slider) and a silent bus for mic capture.
	ensure_bus(&"SFX")
	ensure_bus(&"Music")
	ensure_bus(&"Voice")
	ensure_bus(&"Mic", true)
	# Voices through a wall (muffled) and over the radio (thin, crackly) go
	# through their own buses into Voice, which echoes a little in big rooms.
	if AudioServer.get_bus_index(&"VoiceMuffled") < 0:
		var muffled: int = ensure_bus(&"VoiceMuffled")
		AudioServer.set_bus_send(muffled, &"Voice")
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 900.0
		AudioServer.add_bus_effect(muffled, lp)
	if AudioServer.get_bus_index(&"VoiceRadio") < 0:
		var radio: int = ensure_bus(&"VoiceRadio")
		AudioServer.set_bus_send(radio, &"Voice")
		var bp := AudioEffectBandPassFilter.new()
		bp.cutoff_hz = 1600.0
		bp.resonance = 0.8
		AudioServer.add_bus_effect(radio, bp)
		var dist := AudioEffectDistortion.new()
		dist.mode = AudioEffectDistortion.MODE_CLIP
		dist.drive = 0.35
		AudioServer.add_bus_effect(radio, dist)
	var voice: int = AudioServer.get_bus_index(&"Voice")
	if get_voice_reverb() == null:
		var rev := AudioEffectReverb.new()
		rev.wet = 0.0
		rev.dry = 1.0
		AudioServer.add_bus_effect(voice, rev)


## Creates a bus sending to Master if it does not exist yet.
func ensure_bus(bus_name: StringName, muted: bool = false) -> int:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		return idx
	AudioServer.add_bus()
	idx = AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, &"Master")
	AudioServer.set_bus_mute(idx, muted)
	return idx


## The room echo on the Voice bus (House sets it from the listener's room).
func get_voice_reverb() -> AudioEffectReverb:
	var voice: int = AudioServer.get_bus_index(&"Voice")
	for i: int in AudioServer.get_bus_effect_count(voice):
		if AudioServer.get_bus_effect(voice, i) is AudioEffectReverb:
			return AudioServer.get_bus_effect(voice, i)
	return null


## Sets a bus volume from a linear 0..1 value. Unknown buses are ignored.
func set_bus_volume(bus_name: StringName, linear: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(clampf(linear, 0.0, 1.0)))
	AudioServer.set_bus_mute(idx, linear <= 0.0)


## Plays a positional one-shot under `parent` and frees it when done.
func play_at(stream: AudioStream, parent: Node, position: Vector2, volume_db: float = 0.0) -> void:
	if stream == null or parent == null:
		return
	var player := AudioStreamPlayer2D.new()
	player.stream = stream
	player.volume_db = volume_db
	player.position = position
	player.finished.connect(player.queue_free)
	parent.add_child(player)
	player.play()
