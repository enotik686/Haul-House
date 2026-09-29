class_name Rack3D
extends Node3D
## The van's gear rack in the diorama: a wooden stand, one hook per tool, each
## tool a colored tag with its first letter; a taken tool leaves the hook bare.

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
		View3D.box(tag, Vector3(-0.07, -0.1, -0.02), Vector3(0.07, 0.1, 0.02), Character3D._toy(t.color))
		var l := Label3D.new()
		l.text = tr(t.display_name).substr(0, 1)
		l.font_size = 48
		l.pixel_size = 0.003
		l.modulate = Color(0.08, 0.08, 0.12)
		l.outline_size = 0
		l.position = Vector3(0, 0, 0.025)
		tag.add_child(l)
		_tags.append(tag)


func _process(_delta: float) -> void:
	if rack == null:
		return
	for i: int in _tags.size():
		_tags[i].visible = rack.holders[i] < 0
