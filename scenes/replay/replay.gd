extends Node
## Watches a replay clip in its house (the house runs in replay mode), and
## saves it: the clip goes to user://replays as JSON and a second copy of the
## game renders it to a video with Godot's Movie Maker (--write-movie).
##
## Render mode (started by "Save clip"): ... replay.tscn -- replay=<json> render=1
## plays the clip once without UI and quits.

const REPLAY_DIR: String = "user://replays"

var _clip: Dictionary = {}
var _render: bool = false
var _status: Label


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("replay="):
			var text: String = FileAccess.get_file_as_string(arg.substr(7))
			var parsed: Variant = JSON.parse_string(text)
			if parsed is Dictionary:
				_clip = parsed
		elif arg == "render=1":
			_render = true
	if _clip.is_empty():
		_clip = GameManager.last_replay
	var data: HouseData = GameManager.catalog.house_by_id(StringName(_clip.get("house", "")))
	if data == null or data.scene == null or Replay.duration(_clip) <= 0.0:
		GameManager.go_to_menu()
		return
	GameManager.current_house = data
	var house: House = data.scene.instantiate() as House
	house.replay_clip = _clip
	add_child(house)
	if _render:
		# One pass and out: the movie writer finalizes the file on quit.
		get_tree().create_timer(Replay.duration(_clip) + 0.3).timeout.connect(get_tree().quit)
		return
	_build_ui()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var box := HBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	box.position.y -= 60
	box.add_theme_constant_override("separation", 12)
	layer.add_child(box)
	var save := Button.new()
	save.text = tr("Сохранить ролик")
	save.custom_minimum_size = Vector2(200, 44)
	save.pressed.connect(_save_clip)
	box.add_child(save)
	var back := Button.new()
	back.text = tr("Назад к итогам")
	back.custom_minimum_size = Vector2(200, 44)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(GameManager.RESULTS_SCENE))
	box.add_child(back)
	_status = Label.new()
	_status.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_status.position.y -= 110
	_status.add_theme_color_override(&"font_color", Color(1.0, 0.71, 0.27))
	layer.add_child(_status)
	save.grab_focus()


## Saves the clip as JSON and renders it to an AVI in the background.
func _save_clip() -> void:
	DirAccess.make_dir_recursive_absolute(REPLAY_DIR)
	var stamp: String = Time.get_datetime_string_from_system().replace(":", "-")
	var json_path: String = ProjectSettings.globalize_path("%s/replay_%s.json" % [REPLAY_DIR, stamp])
	var video_path: String = ProjectSettings.globalize_path("%s/replay_%s.avi" % [REPLAY_DIR, stamp])
	var f: FileAccess = FileAccess.open(json_path, FileAccess.WRITE)
	if f == null:
		_status.text = tr("Не удалось сохранить повтор")
		return
	f.store_string(JSON.stringify(_clip))
	f.close()
	var args: PackedStringArray = []
	if OS.has_feature("editor"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(["--write-movie", video_path, "--fixed-fps", "30", "--resolution", "1280x720",
		"res://scenes/replay/replay.tscn", "--", "replay=" + json_path, "render=1"])
	var pid: int = OS.create_process(OS.get_executable_path(), args)
	_status.text = (tr("Ролик сохраняется: %s") % video_path) if pid > 0 else tr("Не удалось запустить запись ролика")
