extends Node
## Audio helpers: bus volumes and one-shot sounds. Game sounds should match
## their noise contribution, so loud mistakes are never quiet.


func _ready() -> void:
	# Voice playback bus (own volume slider) and a silent bus for mic capture.
	ensure_bus(&"SFX")
	ensure_bus(&"Music")
	ensure_bus(&"Voice")
	ensure_bus(&"Mic", true)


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
