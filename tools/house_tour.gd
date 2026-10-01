extends SceneTree
## Dev tool: looks a house over with every room lit and saves pictures from
## several cameras (the whole front, each storey's ends, both outer sides).
## Needs a window.
##   godot --path . --resolution 1600x900 -s res://tools/house_tour.gd -- house=res://resources/houses/family_house.tres out=C:/tmp/tour

var _house: String = "res://resources/houses/family_house.tres"
var _out: String = "user://tour"
var _t: float = 0.0
var _shots: Array = []
var _i: int = -1
var _cam: Camera3D


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var kv: PackedStringArray = arg.split("=", true, 1)
		if kv.size() == 2 and kv[0] == "house":
			_house = kv[1]
		elif kv.size() == 2 and kv[0] == "out":
			_out = kv[1]
	var gm: Node = root.get_node(^"GameManager")
	gm.set(&"skip_intro", true)
	gm.set(&"selected_house", load(_house))
	gm.set(&"current_house", load(_house))
	DirAccess.make_dir_recursive_absolute(_out)
	change_scene_to_file.call_deferred("res://scenes/house/house.tscn")


func _process(delta: float) -> bool:
	_t += delta
	var house: Node = current_scene
	if house == null or not house.has_method(&"debug_knock"):
		return false
	house.set(&"debug_lit_all", true)
	if _shots.is_empty() and _t > 1.0:
		_plan(house)
	if _shots.is_empty():
		return false
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 40.0
		house.add_child(_cam)
	_cam.make_current()
	var k: int = int((_t - 1.2) / 0.6)
	if k >= _shots.size():
		quit()
		return false
	if k != _i and k >= 0:
		if _i >= 0:
			_save(_i)
		_i = k
		var s: Array = _shots[k]
		_cam.position = s[1]
		_cam.look_at(s[2], Vector3.UP)
		if s.size() > 3:
			var layout: HouseLayout = (house.get(&"house") as HouseData).layout
			var r: RoomData = layout.rooms[s[3]]
			var p: MoverState = house.get(&"player")
			p.lane = r.lane
			p.pos = Vector2(r.x0 + 30.0, layout.floor_y[r.storey])
			p.depth = 0.0
	return false


func _save(k: int) -> void:
	var img: Image = root.get_viewport().get_texture().get_image()
	var path: String = _out.path_join("%02d_%s.png" % [k, _shots[k][0]])
	img.save_png(path)
	print("tour: ", path)


func _plan(house: Node) -> void:
	var layout: HouseLayout = (house.get(&"house") as HouseData).layout
	var x0: float = View3D.m(layout.house_x0())
	var x1: float = View3D.m(layout.house_x1())
	var mid: float = (x0 + x1) * 0.5
	var top: float = -View3D.m(layout.floor_y[layout.floor_y.size() - 1]) + 2.5
	var depth: float = View3D.lane_back(layout.lanes() - 1)
	_shots.append(["front", Vector3(mid, top * 0.6, 14.0), Vector3(mid, top * 0.45, depth * 0.5)])
	for s: int in layout.floor_y.size():
		var y: float = -View3D.m(layout.floor_y[s])
		_shots.append(["s%d_left" % s, Vector3(x0 + 2.5, y + 2.2, 5.0), Vector3(x0 + 2.5, y + 0.6, depth * 0.6)])
		_shots.append(["s%d_mid" % s, Vector3(mid, y + 2.2, 5.0), Vector3(mid, y + 0.6, depth * 0.6)])
		_shots.append(["s%d_right" % s, Vector3(x1 - 2.5, y + 2.2, 5.0), Vector3(x1 - 2.5, y + 0.6, depth * 0.6)])
	_shots.append(["side_left", Vector3(x0 - 6.0, top * 0.5, 3.0), Vector3(x0, top * 0.4, depth * 0.5)])
	_shots.append(["side_right", Vector3(x1 + 6.0, top * 0.5, 3.0), Vector3(x1, top * 0.4, depth * 0.5)])
	_shots.append(["back", Vector3(mid, top * 0.7, depth - 12.0), Vector3(mid, top * 0.4, depth * 0.5)])
	# The back rows: the player stands there (the cutaway follows), one shot per room.
	for i: int in layout.rooms.size():
		var r: RoomData = layout.rooms[i]
		if r.lane == 0:
			continue
		var cx: float = View3D.m((r.x0 + r.x1) * 0.5)
		var y: float = -View3D.m(layout.floor_y[r.storey])
		var zb: float = View3D.lane_back(r.lane)
		_shots.append(["back_%d" % i, Vector3(cx, y + 2.4, View3D.lane_front(r.lane) + 4.5), Vector3(cx, y + 0.6, zb + 0.5), i])
	_shots.append(["dummy", Vector3.ZERO, Vector3(0, 0, -1)])
