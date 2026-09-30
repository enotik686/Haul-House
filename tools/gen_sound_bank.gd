extends SceneTree
## Writes resources/audio/sound_bank.tres from the table below: sound name ->
## file name prefix in assets/audio/sfx, level, pitch jitter. Run after adding
## sounds: godot --headless --path . -s res://tools/gen_sound_bank.gd

const DIR: String = "res://assets/audio/sfx/"
const OUT: String = "res://resources/audio/sound_bank.tres"
const TABLE: Array = [
	# Items hitting the floor, by what they are made of (ItemData.debris).
	["thud", "impactWood_heavy", -2.0, 0.1],
	["thud_splinters", "impactWood_heavy", -2.0, 0.1],
	["thud_shards", "impactGlass_heavy", -3.0, 0.08],
	["thud_fluff", "impactSoft_heavy", 0.0, 0.1],
	["thud_paper", "impactSoft_medium", -2.0, 0.12],
	["thud_water", "impactGlass_heavy", -4.0, 0.15],
	["thud_sparks", "impactMetal_heavy", -3.0, 0.08],
	["trip", "impactSoft_medium", -2.0, 0.1],
	["catch", "impactPunch_heavy", 0.0, 0.05],
	["creak", "creak", -1.0, 0.12],
	["door_slam", "doorClose_", -2.0, 0.08],
	["grab", "cloth", -6.0, 0.15],
	["gear", "handleSmallLeather", -6.0, 0.1],
	["deliver", "confirmation_00", -4.0, 0.0],
	["step", "footstep_wood", -14.0, 0.12],
	["step_grass", "footstep_grass", -16.0, 0.12],
	["plank", "impactPlank_medium", -6.0, 0.1],
]


func _initialize() -> void:
	var files: PackedStringArray = DirAccess.get_files_at(DIR)
	var bank := SoundBank.new()
	for row: Array in TABLE:
		var e := SoundEntry.new()
		e.name = StringName(row[0])
		e.volume_db = row[2]
		e.pitch_jitter = row[3]
		for f: String in files:
			if f.begins_with(row[1]) and f.ends_with(".ogg"):
				e.streams.append(load(DIR + f))
		if e.streams.is_empty():
			push_error("no files for %s (%s*)" % [row[0], row[1]])
			continue
		bank.entries.append(e)
		print("%s: %d variants" % [row[0], e.streams.size()])
	DirAccess.make_dir_recursive_absolute(OUT.get_base_dir())
	ResourceSaver.save(bank, OUT)
	quit()
