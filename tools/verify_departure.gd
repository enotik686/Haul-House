extends SceneTree
## Integration check for the real House scene and its departure input.
## godot --headless --path . -s res://tools/verify_departure.gd -- mode=solo
## Use mode=local to require both humans. An optional out=path saves the HUD.

var _mode: String = "solo"
var _out: String = ""
var _t: float = 0.0
var _armed: bool = false
var _pictured: bool = false


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("mode="):
			_mode = arg.substr(5)
		elif arg.begins_with("out="):
			_out = arg.substr(4)
	var gm: Node = root.get_node(^"GameManager")
	gm.set(&"skip_intro", true)
	gm.set(&"mode", 1 if _mode == "local" else 0)
	gm.set(&"current_house", load("res://resources/houses/family_house.tres"))
	change_scene_to_file.call_deferred("res://scenes/house/house.tscn")


func _process(delta: float) -> bool:
	_t += delta
	if not _armed and _t > 1.0 and current_scene != null and current_scene.has_method(&"request_depart_vote"):
		var h: Node = current_scene
		var sim: Object = h.get(&"sim")
		var layout: Object = h.get(&"layout")
		var cargo: Object = sim.get(&"items")[0]
		cargo.set(&"delivered", true)
		var item_data: Object = cargo.get(&"data")
		sim.set(&"money", item_data.call(&"delivered_value", cargo.get(&"integrity")))
		var local_players: Array = h.get(&"local_players")
		for i: int in local_players.size():
			var m: Object = local_players[i]
			m.set(&"pos", Vector2(layout.call(&"van_x") + (i * 2 - 1) * 85.0, layout.get(&"floor_y")[0]))
			m.set(&"vel", Vector2.ZERO)
			m.set(&"grounded", true)
			m.set(&"stun", 0.0)
		Input.action_press(&"p1_depart" if _mode == "local" else &"depart")
		if _mode == "local":
			Input.action_press(&"p2_depart")
		_armed = true
	if _armed and not _pictured and _t > 2.0 and not _out.is_empty():
		_pictured = true
		if DisplayServer.get_name() != "headless":
			root.get_viewport().get_texture().get_image().save_png(_out)
	if _armed and _t > 4.0:
		var result: Object = root.get_node(^"GameManager").get(&"last_result")
		var good: bool = result != null and result.get(&"left_early") and result.get(&"money") > 0 and not result.get(&"won")
		print("departure %s: %s" % [_mode, "PASS" if good else "FAIL"])
		quit(0 if good else 1)
	return false
