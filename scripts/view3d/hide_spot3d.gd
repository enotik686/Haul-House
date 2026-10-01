class_name HideSpot3D
extends Node3D
## A hiding spot in the diorama (HouseLayout.hide_spots): a tall wardrobe
## against the back wall (its doors swing as someone gets in or out) or a
## bush in the yard (it rustles). While someone is inside, two eyes in their
## colour peek out of the dark, so the crew knows who is where. View only.

var spot: Dictionary
var index: int = 0
var sim: CarrySim
## A mover's colour by id (House._mover_color) for the peeking eyes.
var color_of: Callable
var _doors: Array[Node3D] = []
var _eyes: Node3D
var _eye_mat: StandardMaterial3D
var _shake: float = 0.0
var _was: int = -1
var _t: float = 0.0


func setup(p_spot: Dictionary, p_index: int, p_sim: CarrySim, parent_diorama: Diorama) -> void:
	spot = p_spot
	index = p_index
	sim = p_sim
	var lane: int = int(spot["lane"])
	var fy: float = -View3D.m(float(spot["y"]))
	if spot["kind"] == &"wardrobe":
		position = Vector3(View3D.m(float(spot["x"])), fy, View3D.lane_back(lane) + 0.3)
		var wood := View3D.toon(View3D.mat(Color(0.47, 0.31, 0.22)))
		var dark := View3D.mat(Color(0.12, 0.08, 0.06))
		var w: float = View3D.m(HouseLayout.HIDE_HALF)
		View3D.box(self, Vector3(-w, 0.0, -0.26), Vector3(w, 1.05, 0.2), wood)
		View3D.box(self, Vector3(-w + 0.03, 0.04, 0.2), Vector3(w - 0.03, 1.0, 0.205), dark)
		View3D.box(self, Vector3(-w - 0.02, 1.05, -0.28), Vector3(w + 0.02, 1.1, 0.23), wood)
		for side: float in [-1.0, 1.0]:
			var hinge := Node3D.new()
			hinge.position = Vector3(side * (w - 0.03), 0.04, 0.21)
			add_child(hinge)
			var door: MeshInstance3D = View3D.box(hinge, Vector3(0.0, 0.0, 0.0), Vector3(-side * (w - 0.035), 0.96, 0.02), wood)
			door.position.x = -side * (w - 0.035) * 0.5
			View3D.box(hinge, Vector3(-side * (w - 0.08), 0.46, 0.02), Vector3(-side * (w - 0.1), 0.52, 0.04), View3D.mat(Color(0.85, 0.7, 0.35)))
			_doors.append(hinge)
	else:
		position = Vector3(View3D.m(float(spot["x"])), fy, View3D.lane_z(lane) - 0.35)
		# A round, leafy bush (puffs of toon green), big enough to crouch in.
		var leaf: Material = View3D.toon(View3D.mat(Color(0.3, 0.62, 0.32), 0.9))
		var dark_leaf: Material = View3D.toon(View3D.mat(Color(0.2, 0.46, 0.24), 0.9))
		for puff: Array in [[Vector3(0, 0.26, 0), 0.32], [Vector3(-0.26, 0.2, 0.04), 0.24], [Vector3(0.27, 0.19, 0.02), 0.25],
				[Vector3(-0.1, 0.44, -0.04), 0.22], [Vector3(0.14, 0.42, 0.06), 0.2], [Vector3(0.05, 0.14, 0.18), 0.2]]:
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = puff[1]
			sm.height = float(puff[1]) * 1.8
			sm.radial_segments = 14
			sm.rings = 8
			mi.mesh = sm
			mi.material_override = leaf if randi() % 3 != 0 else dark_leaf
			mi.position = puff[0]
			add_child(mi)
	parent_diorama.add_to_lane(lane, self)
	_eyes = Node3D.new()
	_eyes.position = Vector3(0.0, 0.62, 0.24) if spot["kind"] == &"wardrobe" else Vector3(0.0, 0.32, 0.36)
	add_child(_eyes)
	_eye_mat = View3D.glow(Color.WHITE, 3.0)
	_eye_mat.no_depth_test = true
	_eye_mat.render_priority = 2
	for side: float in [-1.0, 1.0]:
		var e: MeshInstance3D = View3D.box(_eyes, Vector3(side * 0.035 - 0.015, -0.008, 0.0), Vector3(side * 0.035 + 0.015, 0.008, 0.01), _eye_mat)
		e.name = "Eye"


func _process(delta: float) -> void:
	if sim == null:
		return
	_t += delta
	var who: int = -1
	for m: MoverState in sim.movers:
		if m.hide == index:
			who = m.id
	if who != _was:
		# Someone got in or out: the doors swing, the bush shakes.
		_shake = 0.5
		_was = who
	_shake = maxf(0.0, _shake - delta)
	var open: float = sin(_shake / 0.5 * PI) * 1.1
	for i: int in _doors.size():
		_doors[i].rotation.y = open * (1.0 if i == 0 else -1.0)
	if _doors.is_empty():
		rotation.z = sin(_t * 40.0) * 0.05 * _shake
	_eyes.visible = who >= 0 and fmod(_t, 4.0) > 0.25
	if who >= 0:
		var c: Color = color_of.call(who) if color_of.is_valid() else Color.WHITE
		_eye_mat.albedo_color = c
		_eye_mat.emission = c
