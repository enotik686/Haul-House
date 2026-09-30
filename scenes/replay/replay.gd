extends Node
## Watches a replay clip in its house (the house runs in replay mode), and
## saves it: the clip goes to user://replays as JSON and a second copy of the
## game renders it to a video with Godot's Movie Maker (--write-movie).
##
## Render mode (started by the save buttons): ... replay.tscn -- replay=<json>
## render=1 [vertical=1] plays the clip once without UI and quits; vertical
## frames the highlight for 9:16 (TikTok, Shorts). When ffmpeg is on PATH the
## AVI is then converted to an mp4 (ffmpeg is not shipped with the game).

const REPLAY_DIR: String = "user://clips"

var _clip: Dictionary = {}
var _render: bool = false
var _vertical: bool = false
var _pid: int = -1
var _video: String = ""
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
		elif arg == "vertical=1":
			_vertical = true
	if _clip.is_empty():
		_clip = GameManager.last_replay
	var data: HouseData = GameManager.catalog.house_by_id(StringName(_clip.get("house", "")))
	if data == null:
		# A generated house is rebuilt from its seed.
		data = HouseGenerator.from_ref(_clip.get("house_ref", ""))
	if data == null or data.scene == null or Replay.duration(_clip) <= 0.0:
		GameManager.go_to_menu()
		return
	GameManager.current_house = data
	var house: House = data.scene.instantiate() as House
	house.replay_clip = _clip
	house.vertical_frame = _vertical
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
	save.text = tr("Видео 16:9")
	save.custom_minimum_size = Vector2(170, 44)
	save.pressed.connect(_save_clip.bind(false))
	box.add_child(save)
	var tall := Button.new()
	tall.text = tr("Видео 9:16 (TikTok)")
	tall.custom_minimum_size = Vector2(200, 44)
	tall.pressed.connect(_save_clip.bind(true))
	box.add_child(tall)
	var folder := Button.new()
	folder.text = tr("Открыть папку")
	folder.custom_minimum_size = Vector2(160, 44)
	folder.pressed.connect(func() -> void:
		DirAccess.make_dir_recursive_absolute(REPLAY_DIR)
		OS.shell_open(ProjectSettings.globalize_path(REPLAY_DIR)))
	box.add_child(folder)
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


## Saves the clip as JSON and renders it to an AVI (16:9 or 9:16) in the
## background; converts it to mp4 afterwards when ffmpeg is installed.
func _save_clip(vertical: bool) -> void:
	if _pid > 0 and OS.is_process_running(_pid):
		_status.text = tr("Предыдущий ролик ещё записывается…")
		return
	var json_path: String = Replay.save(_clip, "replay")
	if json_path.is_empty():
		_status.text = tr("Не удалось сохранить повтор")
		return
	var video_path: String = json_path.get_basename() + ("_9x16" if vertical else "") + ".avi"
	var args: PackedStringArray = []
	if OS.has_feature("editor"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(["--write-movie", video_path, "--fixed-fps", "30", "--resolution", "1080x1920" if vertical else "1280x720",
		"res://scenes/replay/replay.tscn", "--", "replay=" + json_path, "render=1"])
	if vertical:
		args.append("vertical=1")
	_pid = OS.create_process(OS.get_executable_path(), args)
	_video = video_path
	_status.text = (tr("Ролик записывается: %s") % video_path) if _pid > 0 else tr("Не удалось запустить запись ролика")


func _process(_delta: float) -> void:
	if _pid <= 0 or OS.is_process_running(_pid):
		return
	_pid = -1
	if not _has_ffmpeg():
		_status.text = tr("Готово: %s (для mp4 поставьте ffmpeg)") % _video
		return
	if _video.ends_with(".mp4"):
		var ok: bool = FileAccess.file_exists(_video)
		_status.text = (tr("Готово: %s") % _video) if ok else tr("mp4 не получился, остался AVI")
		return
	# Second step in the background too: AVI -> mp4 (H.264 + AAC).
	var mp4: String = _video.get_basename() + ".mp4"
	_pid = OS.create_process("ffmpeg", ["-y", "-loglevel", "error", "-i", _video, "-c:v", "libx264", "-pix_fmt", "yuv420p",
		"-crf", "20", "-c:a", "aac", "-b:a", "128k", mp4])
	_video = mp4
	_status.text = tr("Перевожу в mp4…") if _pid > 0 else (tr("Готово: %s") % _video.get_basename() + ".avi")


## ffmpeg on PATH (the player's own; the game does not ship it).
static func _has_ffmpeg() -> bool:
	var out: Array = []
	return OS.execute("where" if OS.get_name() == "Windows" else "which", ["ffmpeg"], out) == 0
