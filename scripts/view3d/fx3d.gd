class_name Fx3D
extends RefCounted
## One-off diorama effects: noise rings (bigger sound, bigger ring, so players
## see who gave the team away), floating numbers and debris. Each frees itself.

const RING_LIFE: float = 1.1
const RING_COLOR := Color(1.0, 0.71, 0.27)


## An expanding ring facing the camera at a sound's position.
static func ring(parent: Node3D, at: Vector3, power: float) -> void:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.9
	t.outer_radius = 1.0
	t.rings = 40
	t.ring_segments = 6
	mi.mesh = t
	var m := View3D.glow(Color(RING_COLOR, 0.8), 2.0)
	m.no_depth_test = true
	m.render_priority = 2
	mi.material_override = m
	mi.rotation.x = PI * 0.5
	mi.position = at + Vector3(0, 0.3, 0.2)
	mi.scale = Vector3.ONE * 0.1
	parent.add_child(mi)
	var r: float = 0.25 + power * 0.035
	var tw: Tween = mi.create_tween()
	tw.tween_property(mi, ^"scale", Vector3(r, r * 0.6, r), RING_LIFE).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_method(func(a: float) -> void: m.albedo_color.a = a, 0.8, 0.0, RING_LIFE)
	tw.tween_callback(mi.queue_free)


## A number rising and fading over something (damage, fines).
static func popup(parent: Node3D, at: Vector3, text: String, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 44
	l.pixel_size = 0.004
	l.modulate = color
	l.outline_size = 10
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.no_depth_test = true
	l.render_priority = 4
	l.position = at + Vector3(0, 0.6, 0.3)
	parent.add_child(l)
	var tw: Tween = l.create_tween()
	tw.tween_property(l, ^"position:y", l.position.y + 0.45, 1.5)
	tw.parallel().tween_property(l, ^"modulate:a", 0.0, 1.5)
	tw.tween_callback(l.queue_free)


## Bits flying off a hit item (ItemData.debris), more for a harder hit:
## splinters and shards tumble and bounce on the floor, fluff and paper
## flutter down slowly, water splashes, sparks flash. View only.
static func debris(parent: Node3D, at: Vector3, kind: StringName, color: Color, amount: float, floor_y: float) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = clampi(roundi(amount * 1.6), 6, 48)
	p.lifetime = 1.6
	p.position = at + Vector3(0, 0.15, 0.1)
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0, 1, 0.3)
	m.spread = 70.0
	m.initial_velocity_min = 1.0
	m.initial_velocity_max = 2.4
	m.gravity = Vector3(0, -9.8, 0)
	m.angular_velocity_min = -720.0
	m.angular_velocity_max = 720.0
	m.scale_min = 0.6
	m.scale_max = 1.3
	m.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	m.collision_bounce = 0.3
	m.collision_friction = 0.6
	m.color = color
	var mesh: Mesh
	var mat := View3D.toon(View3D.mat(Color.WHITE, 0.7)) as StandardMaterial3D
	mat.vertex_color_use_as_albedo = true
	match kind:
		&"fluff", &"paper":
			m.gravity = Vector3(0, -1.2, 0)
			m.initial_velocity_max = 1.4
			m.damping_min = 1.5
			m.damping_max = 3.0
			m.turbulence_enabled = true
			m.turbulence_noise_strength = 0.6
			p.lifetime = 2.6
			if kind == &"fluff":
				var s := SphereMesh.new()
				s.radius = 0.018
				s.height = 0.036
				s.radial_segments = 6
				s.rings = 3
				mesh = s
			else:
				var q := BoxMesh.new()
				q.size = Vector3(0.05, 0.003, 0.04)
				mesh = q
		&"water":
			m.initial_velocity_max = 1.8
			m.collision_bounce = 0.0
			p.lifetime = 0.9
			var s := SphereMesh.new()
			s.radius = 0.012
			s.height = 0.024
			s.radial_segments = 6
			s.rings = 3
			mesh = s
			mat = View3D.glow(Color(color, 0.8), 0.6)
			mat.vertex_color_use_as_albedo = true
		&"sparks":
			m.initial_velocity_min = 1.8
			m.initial_velocity_max = 3.5
			m.collision_bounce = 0.5
			p.lifetime = 0.7
			var b := BoxMesh.new()
			b.size = Vector3(0.008, 0.008, 0.04)
			mesh = b
			mat = View3D.glow(color, 4.0)
			mat.vertex_color_use_as_albedo = true
		&"shards":
			var b := BoxMesh.new()
			b.size = Vector3(0.035, 0.004, 0.025)
			mesh = b
			mat.roughness = 0.1
			mat.metallic_specular = 1.0
		_:
			var b := BoxMesh.new()
			b.size = Vector3(0.012, 0.012, 0.07)
			mesh = b
	(mesh as PrimitiveMesh).material = mat
	p.process_material = m
	p.draw_pass_1 = mesh
	parent.add_child(p)
	# The floor under the hit, for the bits to land on.
	var floor_box := GPUParticlesCollisionBox3D.new()
	floor_box.size = Vector3(3.0, 0.1, 2.0)
	floor_box.position = Vector3(at.x, floor_y - 0.05, at.z)
	parent.add_child(floor_box)
	p.emitting = true
	var tw: Tween = p.create_tween()
	tw.tween_interval(p.lifetime + 0.4)
	tw.tween_callback(func() -> void:
		p.queue_free()
		floor_box.queue_free())
