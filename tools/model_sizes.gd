extends SceneTree
## Dev tool: prints the bounding box size of every .glb in a folder.
## godot --headless --path . -s res://tools/model_sizes.gd -- dir=res://assets/models/furniture


func _initialize() -> void:
	var dir: String = "res://assets/models/furniture"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("dir="):
			dir = arg.substr(4)
	for f: String in DirAccess.get_files_at(dir):
		if not f.ends_with(".glb"):
			continue
		var scene: PackedScene = load(dir + "/" + f)
		var n: Node = scene.instantiate()
		var box := AABB()
		var first: bool = true
		for m: Node in n.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = m
			var b: AABB = _global_aabb(mi, n)
			box = b if first else box.merge(b)
			first = false
		print("%s  size %s  pos %s" % [f.get_basename(), box.size.snapped(Vector3.ONE * 0.01), box.position.snapped(Vector3.ONE * 0.01)])
		n.free()
	quit()


func _global_aabb(mi: MeshInstance3D, root: Node) -> AABB:
	var t := Transform3D.IDENTITY
	var cur: Node = mi
	while cur != root and cur is Node3D:
		t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t * mi.get_aabb()
