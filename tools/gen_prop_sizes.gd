extends SceneTree
## Writes resources/prop_sizes.json: every furniture model's box at scale 1 in
## metres, [x offset, width, height, depth], so the pure sim can give room
## props a footprint (HouseLayout.prop_blocks) that matches what is drawn.
## Re-run after adding models: godot --headless --path . -s res://tools/gen_prop_sizes.gd


func _initialize() -> void:
	var dir: String = "res://assets/models/furniture"
	var out: Dictionary = {}
	for f: String in DirAccess.get_files_at(dir):
		if not f.ends_with(".glb"):
			continue
		var n: Node3D = (load(dir + "/" + f) as PackedScene).instantiate()
		var box: AABB = _box(n)
		out[f.get_basename()] = [snappedf(box.position.x, 0.001), snappedf(box.size.x, 0.001), snappedf(box.size.y, 0.001), snappedf(box.size.z, 0.001)]
		n.free()
	var file := FileAccess.open("res://resources/prop_sizes.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(out, "\t", true))
	print("prop sizes: %d models" % out.size())
	quit()


## Bounding box of a model in its own space (the same as Diorama.model_box).
func _box(root: Node3D) -> AABB:
	var box := AABB()
	var first: bool = true
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node
		var t: Transform3D = Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != root.get_parent() and cur is Node3D:
			t = (cur as Node3D).transform * t
			cur = cur.get_parent()
		var b: AABB = t * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box
