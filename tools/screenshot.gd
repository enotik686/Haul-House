extends SceneTree
## Dev tool: runs a scene, optionally holds input actions on a schedule, and
## saves a screenshot. Needs a window (not --headless).
##
## godot --path . -s res://tools/screenshot.gd -- scene=res://scenes/house/family_house.tscn
## (the shift intro is skipped unless intro=1)
##     mode=local house=res://resources/houses/mansion.tres out=user://shot.png time=3 press="move_right@0-2;climb@0.5-1.5;grab@2.1-2.2" noise=100@1

var _scene: String = "res://scenes/main_menu/main_menu.tscn"
var _out: String = "user://screenshot.png"
var _clip_out: String = ""
var _time: float = 2.0
## [action, start, end]
var _presses: Array = []
## [level, time]: set NoiseManager level once (e.g. to wake the monster).
var _noise: Array = []
## [method, arg, time]: call=... once.
var _call: Array = []
var _t: float = 0.0
var _started: bool = false


func _initialize() -> void:
	# Scripted presses start at once: no shift intro unless intro=1.
	root.get_node(^"GameManager").set(&"skip_intro", true)
	for arg: String in OS.get_cmdline_user_args():
		var kv: PackedStringArray = arg.split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"scene":
				_scene = kv[1]
			"house":
				# Which house a direct house.tscn run shows (a HouseData .tres path).
				var gm0: Node = root.get_node(^"GameManager")
				gm0.set(&"current_house", load(kv[1]))
			"mode":
				# solo | local | online (GameManager.Mode), untyped: autoloads are not
				# visible to a main-loop script at parse time.
				var gm: Node = root.get_node(^"GameManager")
				gm.set(&"mode", ["solo", "local", "online"].find(kv[1]))
			"intro":
				root.get_node(^"GameManager").set(&"skip_intro", kv[1] != "1")
			"out":
				_out = kv[1]
			"clip":
				# Also save the house's replay record (JSON) here.
				_clip_out = kv[1]
			"time":
				_time = kv[1].to_float()
			"noise":
				var nv: PackedStringArray = kv[1].split("@")
				_noise = [nv[0].to_float(), nv[1].to_float()]
			"call":
				# call=method:arg@t calls a method of the scene once (dev hooks).
				var cv: PackedStringArray = kv[1].split("@")
				_call = [cv[0].get_slice(":", 0), cv[0].get_slice(":", 1), cv[1].to_float()]
			"press":
				for spec: String in kv[1].split(";", false):
					var parts: PackedStringArray = spec.split("@")
					var span: PackedStringArray = parts[1].split("-")
					_presses.append([StringName(parts[0]), span[0].to_float(), span[1].to_float()])
	change_scene_to_file.call_deferred(_scene)


func _process(delta: float) -> bool:
	_t += delta
	# An action may have several windows: it is held while any of them is on.
	var held: Dictionary[StringName, bool] = {}
	for p: Array in _presses:
		held[p[0]] = held.get(p[0], false) or (_t >= p[1] and _t < p[2])
	for action: StringName in held:
		if held[action] and not Input.is_action_pressed(action):
			Input.action_press(action)
		elif not held[action] and Input.is_action_pressed(action):
			Input.action_release(action)
	if not _noise.is_empty() and _t >= _noise[1]:
		root.get_node(^"NoiseManager").call(&"set_level", _noise[0])
		_noise = []
	if not _call.is_empty() and _t >= _call[2] and current_scene != null:
		current_scene.call(StringName(_call[0]), int(_call[1]))
		_call = []
	if _t >= _time and not _started:
		_started = true
		_save.call_deferred()
	return false


func _save() -> void:
	await process_frame
	# Headless (no renderer) the tool still runs the scripted scenario: a
	# window-free smoke test of a scene, just without the picture.
	if DisplayServer.get_name() == "headless":
		print("screenshot: headless, scenario ran, no image")
	else:
		var img: Image = root.get_viewport().get_texture().get_image()
		var path: String = ProjectSettings.globalize_path(_out)
		img.save_png(path)
		print("screenshot: ", path)
	if not _clip_out.is_empty() and current_scene != null and current_scene.has_method(&"finish_from_host"):
		var clip: Dictionary = current_scene.call(&"_replay_clip_now")
		var f: FileAccess = FileAccess.open(_clip_out, FileAccess.WRITE)
		f.store_string(JSON.stringify(clip))
		f.close()
		print("clip: ", _clip_out)
	quit()
