class_name MusicDirector
extends Node
## The shift's music and ambience. Three synchronized layers (one
## AudioStreamSynchronized on the Music bus) follow the danger: a quiet pad,
## a heartbeat bass once noise passes 70, the chase when a monster is awake;
## under noise 20 the music almost goes away (silence is part of the fear).
## Music ducks while someone nearby talks. The house hum (HouseData.ambience)
## and crickets outside play on the SFX bus. Numbers are the mix, not balance.

const PAD: String = "res://assets/audio/music/pad.wav"
const PULSE: String = "res://assets/audio/music/pulse.wav"
const CHASE: String = "res://assets/audio/music/chase.wav"
const AMBIENCE_DIR: String = "res://assets/audio/ambience/"
## Layer volumes (dB) at rest and full; -60 = off.
const OFF: float = -60.0
const DUCK: float = -4.0

## Set by House each frame.
var noise: float = 0.0
var monster_awake: bool = false
var talking: bool = false

var _music: AudioStreamPlayer
var _sync: AudioStreamSynchronized
var _levels: PackedFloat32Array = PackedFloat32Array([OFF, OFF, OFF])
var _duck: float = 0.0


## Starts the music and the house's ambience (empty = none).
func start(ambience: StringName) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_sync = AudioStreamSynchronized.new()
	_sync.stream_count = 3
	var paths: PackedStringArray = [PAD, PULSE, CHASE]
	for i: int in 3:
		_sync.set_sync_stream(i, load(paths[i]))
		_sync.set_sync_stream_volume(i, OFF)
	_music = AudioStreamPlayer.new()
	_music.stream = _sync
	_music.bus = &"Music"
	add_child(_music)
	_music.play()
	for a: StringName in [ambience, &"crickets"]:
		var path: String = AMBIENCE_DIR + "%s.wav" % a
		if a.is_empty() or not ResourceLoader.exists(path):
			continue
		var p := AudioStreamPlayer.new()
		p.stream = load(path)
		p.bus = &"SFX"
		p.volume_db = -14.0 if a == &"crickets" else -10.0
		add_child(p)
		p.play()


func _process(delta: float) -> void:
	if _sync == null:
		return
	# Targets per layer: pad, pulse, chase.
	var pad: float = lerpf(-22.0, -9.0, clampf((noise - 5.0) / 40.0, 0.0, 1.0))
	var pulse: float = OFF if noise < 55.0 else lerpf(-24.0, -6.0, clampf((noise - 55.0) / 30.0, 0.0, 1.0))
	var chase: float = -3.0 if monster_awake else OFF
	if monster_awake:
		pad = -16.0
	_duck = move_toward(_duck, DUCK if talking else 0.0, delta * 12.0)
	var want: PackedFloat32Array = [pad, pulse, chase]
	for i: int in 3:
		# Fade in fast, out slowly.
		var rate: float = 30.0 if want[i] > _levels[i] else 10.0
		_levels[i] = move_toward(_levels[i], want[i], delta * rate)
		_sync.set_sync_stream_volume(i, _levels[i] + _duck)
