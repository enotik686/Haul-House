extends Node
## Proximity voice chat. Captures the local mic, sends it to everyone in the
## session and plays each remote player at their mover through a VoiceSpeaker.
## How loud a speaker is for you is decided by the house (distance + rooms,
## VoiceMath.proximity_gain): friends in another room are not heard at all.
##
## Codecs:
##   "steam" - Steam Voice (Opus inside Steam) when SteamService is available.
##   "mulaw" - Godot mic capture (AudioEffectCapture on the muted Mic bus),
##             16 kHz mono, 1 byte per sample; local tests and non-Steam builds.
## Voice packets are unreliable: a lost packet is a short gap, never a delay.
## Only active during a network shift (speakers registered).

const RATE: float = 16000.0
## Mulaw frames are sent in chunks of this many samples (40 ms).
const CHUNK: int = 640
## Voice gate stays open this long after the level drops.
const GATE_HOLD: float = 0.35
## Steam Voice buffers are fetched with this size.
const STEAM_BUFFER: int = 8192
const STEAM_VOICE_OK: int = 0

## Steam Voice or mulaw.
var codec: StringName = &"mulaw"
## Debug/test source: when > 0, a sine of this frequency replaces the mic.
var test_tone_hz: float = 0.0
## Counters for tests and a debug overlay.
var packets_sent: int = 0
var packets_received: int = 0
var last_received_rms: float = 0.0
## Local talk level 0..1 (for the "you are talking" indicator).
var local_level: float = 0.0
## True while the local player holds the radio key: packets are marked "r".
var radio: bool = false

var _speakers: Dictionary[int, VoiceSpeaker] = {}
var _capture: AudioEffectCapture
var _mic: AudioStreamPlayer
var _pending := PackedFloat32Array()
var _gate: float = 0.0
var _tone_phase: float = 0.0
var _recording: bool = false
var _testing: bool = false
## The garage hub online: everyone heard at full volume, no rooms.
var _hub: bool = false
var _hub_listener: AudioListener3D


func _ready() -> void:
	NetService.received.connect(_on_received)


## Registers the voice of a remote peer; its audio starts playing through it.
func register_speaker(peer_id: int, speaker: VoiceSpeaker) -> void:
	_speakers[peer_id] = speaker
	_start()


func unregister_speaker(peer_id: int) -> void:
	_speakers.erase(peer_id)
	if _speakers.is_empty():
		_stop()


func speaker_of(peer_id: int) -> VoiceSpeaker:
	return _speakers.get(peer_id)


func _start() -> void:
	if _recording or SettingsManager.voice_mode == "off":
		return
	_recording = true
	if SteamService.available and test_tone_hz <= 0.0:
		codec = &"steam"
		Engine.get_singleton("Steam").startVoiceRecording()
		return
	codec = &"mulaw"
	if DisplayServer.get_name() == "headless" or test_tone_hz > 0.0:
		return
	_open_mic()


## Godot's own mic capture on the muted Mic bus (mulaw codec and mic test).
func _open_mic() -> void:
	if _mic != null:
		return
	var bus: int = AudioBus.ensure_bus(&"Mic", true)
	_capture = null
	for i: int in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectCapture:
			_capture = AudioServer.get_bus_effect(bus, i)
	if _capture == null:
		_capture = AudioEffectCapture.new()
		AudioServer.add_bus_effect(bus, _capture)
	_mic = AudioStreamPlayer.new()
	_mic.stream = AudioStreamMicrophone.new()
	_mic.bus = &"Mic"
	add_child(_mic)
	_mic.play()


## The online garage (hub): a speaker per other peer at full volume, not
## placed anywhere; follows peers joining and leaving. House takes over with
## its own speakers when the shift starts (leave_hub from the garage).
func enter_hub() -> void:
	if _hub:
		return
	_hub = true
	_hub_listener = AudioListener3D.new()
	add_child(_hub_listener)
	_hub_listener.make_current()
	EventBus.net_peer_joined.connect(_hub_sync)
	EventBus.net_peer_left.connect(_hub_sync)
	_hub_sync()


func leave_hub() -> void:
	if not _hub:
		return
	_hub = false
	EventBus.net_peer_joined.disconnect(_hub_sync)
	EventBus.net_peer_left.disconnect(_hub_sync)
	for peer: int in _speakers.keys():
		var s: VoiceSpeaker = _speakers[peer]
		if s.get_parent() == self:
			unregister_speaker(peer)
			s.queue_free()
	if _hub_listener != null:
		_hub_listener.queue_free()
		_hub_listener = null


func _hub_sync(_peer: int = 0) -> void:
	if not _hub:
		return
	var peers: PackedInt32Array = NetService.peer_ids() if NetService.is_online() else PackedInt32Array()
	var me: int = multiplayer.get_unique_id() if NetService.is_online() else 0
	for peer: int in _speakers.keys():
		if not peers.has(peer) and _speakers[peer].get_parent() == self:
			var gone: VoiceSpeaker = _speakers[peer]
			unregister_speaker(peer)
			gone.queue_free()
	for peer: int in peers:
		if peer == me or _speakers.has(peer):
			continue
		var s := VoiceSpeaker.new()
		s.peer_id = peer
		s.gain = SettingsManager.player_voice_gain(SteamService.friend_name(peer) if SteamService.available else "")
		s.panning_strength = 0.0
		add_child(s)
		register_speaker(peer, s)


## Offline shifts (solo, two on one screen): the mic is only measured, so a
## scream can be heard by the house (House._voice_noise reads local_level).
var _listening: bool = false

func listen(on: bool) -> void:
	_listening = on and SettingsManager.voice_mode != "off"
	if _listening and DisplayServer.get_name() != "headless":
		_open_mic()
	elif not _listening and not _testing and not _recording and _mic != null:
		_mic.queue_free()
		_mic = null


## The settings' mic test: capture without sending, local_level shows it.
func mic_test(on: bool) -> void:
	_testing = on
	if on and DisplayServer.get_name() != "headless":
		_open_mic()
	elif not on and not _recording and _mic != null:
		_mic.queue_free()
		_mic = null


func _stop() -> void:
	if not _recording:
		return
	_recording = false
	if codec == &"steam" and SteamService.available:
		Engine.get_singleton("Steam").stopVoiceRecording()
	if _mic != null:
		_mic.queue_free()
		_mic = null
	_pending.clear()


func _process(delta: float) -> void:
	local_level = maxf(0.0, local_level - delta * 2.0)
	if (_testing or _listening) and not _recording and _capture != null:
		var frames: PackedVector2Array = _capture.get_buffer(_capture.get_frames_available())
		if not frames.is_empty():
			local_level = maxf(local_level, minf(1.0, VoiceMath.rms(VoiceMath.to_mono_rate(frames, AudioServer.get_mix_rate(), RATE)) * 4.0))
	if not _recording or not NetService.is_online():
		return
	# The radio key (B) talks over the radio even in push-to-talk mode.
	radio = SettingsManager.voice_mode != "off" and Input.is_action_pressed(&"radio_talk")
	var talking: bool = SettingsManager.voice_mode == "open" or radio \
		or (SettingsManager.voice_mode == "ptt" and Input.is_action_pressed(&"push_to_talk"))
	if codec == &"steam":
		_send_steam(talking)
	else:
		_send_mulaw(delta, talking)


func _send_steam(talking: bool) -> void:
	var steam: Object = Engine.get_singleton("Steam")
	var avail: Dictionary = steam.getAvailableVoice()
	if int(avail.get("result", -1)) != STEAM_VOICE_OK or int(avail.get("buffer_size", 0)) <= 0:
		return
	var voice: Dictionary = steam.getVoice(STEAM_BUFFER)
	if int(voice.get("result", -1)) != STEAM_VOICE_OK or not talking:
		return
	var data: PackedByteArray = voice.get("buffer", PackedByteArray())
	var written: int = int(voice.get("written", data.size()))
	if written <= 0:
		return
	local_level = 1.0
	NetService.send(0, &"voice", {"c": &"steam", "d": data.slice(0, written), "r": radio}, false)
	packets_sent += 1


func _send_mulaw(delta: float, talking: bool) -> void:
	var samples: PackedFloat32Array
	if test_tone_hz > 0.0:
		var n: int = roundi(delta * RATE)
		samples.resize(n)
		for i: int in n:
			samples[i] = 0.5 * sin(_tone_phase)
			_tone_phase = fmod(_tone_phase + TAU * test_tone_hz / RATE, TAU)
	elif _capture != null:
		var frames: PackedVector2Array = _capture.get_buffer(_capture.get_frames_available())
		samples = VoiceMath.to_mono_rate(frames, AudioServer.get_mix_rate(), RATE)
	if samples.is_empty():
		return
	# Voice gate: open while loud enough, held a little so words are not clipped.
	var level: float = VoiceMath.rms(samples)
	if level >= SettingsManager.mic_gate:
		_gate = GATE_HOLD
	else:
		_gate -= delta
	if not talking or _gate <= 0.0:
		_pending.clear()
		return
	local_level = minf(1.0, level * 4.0)
	_pending.append_array(samples)
	while _pending.size() >= CHUNK:
		var chunk: PackedFloat32Array = _pending.slice(0, CHUNK)
		_pending = _pending.slice(CHUNK)
		NetService.send(0, &"voice", {"c": &"mulaw", "d": VoiceMath.mulaw_encode(chunk), "r": radio}, false)
		packets_sent += 1


func _on_received(from: int, kind: StringName, data: Variant) -> void:
	if kind != &"voice":
		return
	var speaker: VoiceSpeaker = _speakers.get(from)
	if speaker == null:
		return
	var samples: PackedFloat32Array
	if data["c"] == &"steam":
		if not SteamService.available:
			return
		var out: Dictionary = Engine.get_singleton("Steam").decompressVoice(data["d"], int(RATE), 22050)
		if int(out.get("result", -1)) != STEAM_VOICE_OK:
			return
		var pcm: PackedByteArray = out.get("uncompressed", PackedByteArray())
		samples = VoiceMath.pcm16_to_float(pcm.slice(0, int(out.get("size", pcm.size()))))
	else:
		samples = VoiceMath.mulaw_decode(data["d"])
	packets_received += 1
	last_received_rms = VoiceMath.rms(samples)
	if data.get("r", false):
		speaker.radio_ms = Time.get_ticks_msec()
	speaker.push_samples(samples)
