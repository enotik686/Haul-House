class_name Rack3D
extends Node3D
## The van's gear rack in the diorama: a wooden stand, one hook per tool, each
## tool a little model of itself (ToolModel); a taken tool leaves the hook bare.

const HOOK_H: float = 0.62

var rack: ToolRack
var _tags: Array[Node3D] = []


func setup(p_rack: ToolRack) -> void:
	rack = p_rack
	if rack.spots.is_empty():
		return
	var y: float = -View3D.m(rack.spots[0].y)
	var z: float = View3D.lane_z(0) - 0.35
	var x0: float = View3D.m(rack.spots[0].x) - 0.2
	var x1: float = View3D.m(rack.spots[rack.spots.size() - 1].x) + 0.2
	var wood := View3D.mat(Color(0.42, 0.29, 0.2))
	View3D.box(self, Vector3(x0, y, z - 0.03), Vector3(x0 + 0.04, y + HOOK_H + 0.08, z + 0.03), wood)
	View3D.box(self, Vector3(x1 - 0.04, y, z - 0.03), Vector3(x1, y + HOOK_H + 0.08, z + 0.03), wood)
	View3D.box(self, Vector3(x0, y + HOOK_H + 0.04, z - 0.03), Vector3(x1, y + HOOK_H + 0.09, z + 0.03), wood)
	for i: int in rack.spots.size():
		var t: ToolData = rack.tools[i]
		var tag := Node3D.new()
		tag.position = Vector3(View3D.m(rack.spots[i].x), y + HOOK_H - 0.08, z + 0.04)
		add_child(tag)
		# The tool itself on a peg (ToolModel), hanging under the bar.
		View3D.box(tag, Vector3(-0.008, 0.08, -0.03), Vector3(0.008, 0.16, -0.01), wood)
		var model: Node3D = ToolModel.build(t.id, t.color)
		model.scale = Vector3.ONE * 1.4
		model.position.y = -0.1
		tag.add_child(model)
		_tags.append(tag)


func _process(_delta: float) -> void:
	if rack == null:
		return
	for i: int in _tags.size():
		_tags[i].visible = rack.holders[i] < 0
