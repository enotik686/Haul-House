class_name SoundBank
extends Resource
## Recorded sounds by the names Sfx.play uses (resources/audio/sound_bank.tres,
## written by tools/gen_sound_bank.gd). A name without an entry falls back to
## Sfx's synthesized placeholder, so sounds are replaced one by one.

@export var entries: Array[SoundEntry] = []

var _by_name: Dictionary[StringName, SoundEntry] = {}


func find(sound: StringName) -> SoundEntry:
	if _by_name.is_empty():
		for e: SoundEntry in entries:
			_by_name[e.name] = e
	return _by_name.get(sound)
