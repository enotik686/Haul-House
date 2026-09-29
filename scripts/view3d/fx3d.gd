class_name Fx3D
extends RefCounted
## One-off diorama effects: noise rings (bigger sound, bigger ring, so players
## see who gave the team away) and floating numbers. Each frees itself.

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
