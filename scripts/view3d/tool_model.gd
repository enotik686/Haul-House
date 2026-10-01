class_name ToolModel
extends RefCounted
## Little toy models of the gear (ToolData.id), built from primitives, about
## 0.2-0.3 m: hung on the van rack, and small ones on a mover's belt. Unknown
## ids get a tool box.


static func build(id: StringName, tint: Color) -> Node3D:
	var n := Node3D.new()
	var dark := Character3D._toy(Color(0.18, 0.18, 0.22))
	var main := Character3D._toy(tint)
	match id:
		&"flashlight":
			_cyl(n, Vector3(0, -0.02, 0), 0.03, 0.03, 0.17, dark)
			_cyl(n, Vector3(0, 0.08, 0), 0.05, 0.035, 0.05, main)
			_cyl(n, Vector3(0, 0.106, 0), 0.044, 0.044, 0.006, View3D.glow(Color(1.0, 0.95, 0.7), 2.5))
			View3D.box(n, Vector3(-0.012, -0.0, 0.028), Vector3(0.012, 0.03, 0.036), main)
		&"cart":
			# A hand truck: two rails, a handle, a toe plate and two wheels.
			for s: float in [-0.06, 0.06]:
				View3D.box(n, Vector3(s - 0.008, -0.12, -0.008), Vector3(s + 0.008, 0.14, 0.008), main)
			View3D.box(n, Vector3(-0.07, 0.13, -0.01), Vector3(0.07, 0.15, 0.01), main)
			View3D.box(n, Vector3(-0.07, -0.13, -0.0), Vector3(0.07, -0.12, 0.07), dark)
			for s: float in [-0.075, 0.075]:
				var w: MeshInstance3D = _cyl(n, Vector3(s, -0.11, -0.03), 0.035, 0.035, 0.02, dark)
				w.rotation_degrees.z = 90.0
		&"radio":
			View3D.box(n, Vector3(-0.04, -0.08, -0.025), Vector3(0.04, 0.06, 0.025), main)
			View3D.box(n, Vector3(-0.03, -0.06, 0.025), Vector3(0.03, 0.0, 0.03), dark)
			_cyl(n, Vector3(0.025, 0.11, 0), 0.006, 0.006, 0.1, dark)
			View3D.box(n, Vector3(-0.025, 0.02, 0.025), Vector3(-0.01, 0.035, 0.032), View3D.glow(Color(0.4, 1.0, 0.5), 2.0))
		&"rags":
			for s: float in [-0.045, 0.045]:
				var b: MeshInstance3D = _ball(n, Vector3(s, -0.02, 0), 0.05, main)
				b.scale = Vector3(1.0, 0.55, 1.4)
			View3D.box(n, Vector3(-0.09, -0.002, -0.004), Vector3(0.09, 0.006, 0.004), dark)
		&"rope":
			for k: int in 3:
				var t := MeshInstance3D.new()
				var tm := TorusMesh.new()
				tm.inner_radius = 0.055 - k * 0.008
				tm.outer_radius = 0.075 - k * 0.008
				t.mesh = tm
				t.material_override = main
				t.rotation_degrees.x = 90.0
				t.position = Vector3(0, 0, k * 0.012)
				n.add_child(t)
			View3D.box(n, Vector3(0.05, -0.13, -0.006), Vector3(0.062, -0.04, 0.006), main)
		&"straps":
			var belt := MeshInstance3D.new()
			var bm := TorusMesh.new()
			bm.inner_radius = 0.06
			bm.outer_radius = 0.075
			belt.mesh = bm
			belt.material_override = main
			belt.rotation_degrees.x = 90.0
			belt.scale = Vector3(1.0, 1.0, 0.35)
			n.add_child(belt)
			View3D.box(n, Vector3(-0.03, -0.09, -0.012), Vector3(0.03, -0.055, 0.012), Character3D._toy(Color(0.8, 0.75, 0.6)))
		_:
			View3D.box(n, Vector3(-0.08, -0.05, -0.04), Vector3(0.08, 0.04, 0.04), main)
			View3D.box(n, Vector3(-0.04, 0.04, -0.01), Vector3(0.04, 0.06, 0.01), dark)
	return n


static func _cyl(parent: Node3D, at: Vector3, top: float, bottom: float, h: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 12
	mi.mesh = c
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)
	return mi


static func _ball(parent: Node3D, at: Vector3, r: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	mi.mesh = s
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)
	return mi
