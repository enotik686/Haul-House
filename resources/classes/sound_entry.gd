class_name SoundEntry
extends Resource
## One named sound of the SoundBank: a few recorded variants (one is picked at
## random), its level and a little random pitch so repeats do not sound canned.

@export var name: StringName = &""
@export var streams: Array[AudioStream] = []
@export var volume_db: float = 0.0
@export var pitch_jitter: float = 0.08
