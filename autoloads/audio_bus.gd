extends Node
## Audio helpers: bus volumes and one-shot sounds. Game sounds should match
## their noise contribution, so loud mistakes are never quiet.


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
