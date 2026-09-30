class_name Character3D
extends Node3D
## A mover as a little toy figure: big head, round body, stubby limbs, built
## from primitives so every outfit piece (CosmeticData) is its own mesh.
## Follows a MoverState; animates walking, carrying, jumping, landing,
## tripping over (stun) and breathing. Name, pace pips, talk marks and speech
## bubbles float above. No gameplay logic here.

const SKIN := Color(0.96, 0.78, 0.62)
const SHOE := Color(0.1, 0.1, 0.13)
const HAIR := Color(0.32, 0.2, 0.13)
## Turn towards the walking direction, but keep the face a bit to the camera.
const FACE_ANGLE: float = 36.0

var mover: MoverState
var color: Color = Color(0.31, 0.63, 1.0)
var display_name: String = ""
## Speech bubble text (already translated), empty = none.
var bubble: String = ""
## 0..1 how loud this player is talking right now.
var talking: float = 0.0
var pieces: Dictionary[StringName, CosmeticData] = {}
## The outfit as ids (kept for replays).
var outfit_ids: Dictionary[StringName, StringName] = {}
## Flashlight strength this frame (1 = full; the Mistress dims it, set by House).
var torch_scale: float = 1.0

var _body: Node3D
var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _outfit_root: Node3D
var _name_label: Label3D
var _pace_label: Label3D
var _bubble_label: Label3D
var _walk: float = 0.0
var _turn: float = FACE_ANGLE
var _was_grounded: bool = true
var _squash: float = 0.0
var _t: float = 0.0
var _lane_z: float = INF
## Set by House: the cutaway fades views in rows in front of the camera's.
var diorama: Diorama
var _geo: Array[GeometryInstance3D] = []
var _faded: float = -1.0
var _torch: SpotLight3D
## Meshes with the outline in the player colour (collected after dressing).
var _outlined: Array[MeshInstance3D] = []


func setup(p_mover: MoverState, p_color: Color, p_name: String) -> void:
	mover = p_mover
	color = p_color
	display_name = p_name
	_build()
	_dress()
	if mover != null:
		position = View3D.world(mover.pos, mover.lane)


func set_outfit(ids: Dictionary[StringName, StringName]) -> void:
	outfit_ids = ids.duplicate()
	pieces = Outfit.pieces(ids, GameManager.catalog)
	if _body != null:
		_dress()


## Toy body parts. Pivots: hips at 0.26, legs hang from the hips, arms from
## the shoulders, head on the neck.
func _build() -> void:
	_body = Node3D.new()
	add_child(_body)
	_hips = Node3D.new()
	_hips.position = Vector3(0, 0.25, 0)
	_body.add_child(_hips)
	_leg_l = _limb(_hips, Vector3(-0.055, 0, 0), 0.052, 0.22)
	_leg_r = _limb(_hips, Vector3(0.055, 0, 0), 0.052, 0.22)
	for leg: Node3D in [_leg_l, _leg_r]:
		var shoe := _mesh(leg, _box(Vector3(0.09, 0.05, 0.14)), Vector3(0, -0.225, 0.025), SHOE)
		shoe.name = "Shoe"
	_torso = Node3D.new()
	_torso.position = Vector3(0, 0.02, 0)
	_hips.add_child(_torso)
	var chest := _mesh(_torso, _capsule(0.13, 0.34), Vector3(0, 0.15, 0), color)
	chest.name = "Chest"
	chest.scale = Vector3(1.0, 1.0, 0.8)
	_arm_l = _limb(_torso, Vector3(-0.15, 0.26, 0), 0.042, 0.2)
	_arm_r = _limb(_torso, Vector3(0.15, 0.26, 0), 0.042, 0.2)
	for arm: Node3D in [_arm_l, _arm_r]:
		_mesh(arm, _sphere(0.045), Vector3(0, -0.22, 0), SKIN).name = "Hand"
	_head = Node3D.new()
	_head.position = Vector3(0, 0.31, 0)
	_torso.add_child(_head)
	_mesh(_head, _sphere(0.145), Vector3(0, 0.13, 0), SKIN).name = "Skull"
	# Hair on the back and top of the head (hats sit over it).
	var hair := _mesh(_head, _sphere(0.152), Vector3(0, 0.145, -0.018), HAIR)
	hair.name = "Hair"
	hair.scale = Vector3(1.0, 0.95, 0.92)
	# Face on the +z side: eyes, nose, cheeks, a small smile.
	for side: float in [-1.0, 1.0]:
		_mesh(_head, _sphere(0.022), Vector3(side * 0.05, 0.15, 0.13), Color(0.08, 0.06, 0.1))
		_mesh(_head, _sphere(0.008), Vector3(side * 0.05 + 0.007, 0.158, 0.148), Color(1, 1, 1))
		var cheek := _mesh(_head, _sphere(0.025), Vector3(side * 0.085, 0.1, 0.11), Color(0.98, 0.55, 0.52))
		cheek.scale = Vector3(1, 0.6, 0.4)
	_mesh(_head, _sphere(0.02), Vector3(0, 0.12, 0.148), SKIN.darkened(0.08))
	var smile := _mesh(_head, _box(Vector3(0.05, 0.008, 0.01)), Vector3(0, 0.075, 0.135), Color(0.4, 0.2, 0.18))
	smile.name = "Smile"
	_outfit_root = Node3D.new()
	add_child(_outfit_root)
	# Floating labels.
	_name_label = _label(0.0024, 26)
	_name_label.position = Vector3(0, 0.98, 0)
	_name_label.text = display_name
	_pace_label = _label(0.0022, 24)
	_pace_label.position = Vector3(0, 0.88, 0)
	_pace_label.modulate = Color(1.0, 0.72, 0.28)
	_bubble_label = _label(0.003, 30)
	_bubble_label.position = Vector3(0, 1.12, 0)
	# Flashlight (a tool with light_radius_mul > 1): a beam in the walking
	# direction, visible in the volumetric haze.
	_torch = SpotLight3D.new()
	_torch.light_color = Color(1.0, 0.93, 0.78)
	_torch.spot_range = 3.2
	_torch.spot_angle = 22.0
	_torch.spot_attenuation = 0.8
	_torch.light_volumetric_fog_energy = 2.5
	_torch.shadow_enabled = SettingsManager.quality == "high"
	_torch.position = Vector3(0, 0.42, 0.12)
	_torch.visible = false
	add_child(_torch)


func _process(delta: float) -> void:
	if mover == null:
		return
	_t += delta
	visible = mover.present
	var target_z: float = View3D.lane_z(mover.lane)
	_lane_z = target_z if _lane_z == INF else lerpf(_lane_z, target_z, minf(1.0, delta * 6.0))
	var p: Vector3 = View3D.world(mover.pos, mover.lane)
	position = Vector3(p.x, p.y, _lane_z)
	_apply_fade(mover.lane)
	var speed: float = absf(mover.vel.x)
	_walk += speed * delta * 0.07
	var moving: float = minf(1.0, speed / 50.0)
	# Facing, eased.
	var want: float = FACE_ANGLE * float(mover.face)
	_turn = lerpf(_turn, want, minf(1.0, delta * 10.0))
	_body.rotation_degrees.y = _turn
	_outfit_root.rotation_degrees.y = _turn
	# Landing squash.
	if mover.grounded and not _was_grounded:
		_squash = 1.0
	_was_grounded = mover.grounded
	_squash = maxf(0.0, _squash - delta * 5.0)
	var breathe: float = sin(_t * 2.2) * 0.012
	var sq: float = _squash * 0.18
	_body.scale = Vector3(1.0 + sq * 0.6, 1.0 - sq + breathe, 1.0 + sq * 0.6)
	_outfit_root.scale = _body.scale
	# Legs and arms swing; carrying lifts both arms forward.
	var swing: float = sin(_walk * 2.0) * 0.7 * moving
	_leg_l.rotation.x = swing
	_leg_r.rotation.x = -swing
	var carrying: bool = mover.item != null
	if carrying:
		var lift: float = -1.25 - 0.1 * sin(_walk * 2.0) * moving
		_arm_l.rotation.x = lift
		_arm_r.rotation.x = lift
	else:
		_arm_l.rotation.x = -swing * 0.8
		_arm_r.rotation.x = swing * 0.8
	if not mover.grounded:
		_leg_l.rotation.x = -0.5
		_leg_r.rotation.x = 0.3
	_hips.position.y = 0.25 + absf(sin(_walk * 2.0)) * 0.025 * moving
	# Heavy load: lean forward a little.
	_torso.rotation.x = (1.0 - mover.speed_mul) * 0.35 if carrying else 0.0
	# Stunned: tipped over, dizzy.
	var tip: float = deg_to_rad(80.0) * float(mover.face) if mover.stun > 0.0 else 0.0
	rotation.z = lerp_angle(rotation.z, -tip, minf(1.0, delta * 12.0))
	_head.rotation.z = sin(_t * 12.0) * 0.3 if mover.stun > 0.0 else 0.0
	_update_torch(delta)
	_update_labels()


func _update_torch(delta: float) -> void:
	var has: bool = mover.present and mover.stun <= 0.0 and mover.tool != null and mover.tool.light_radius_mul > 1.0
	_torch.visible = has
	if not has:
		return
	# Points along the walk (SpotLight3D shines down -z), a little downwards.
	var yaw: float = -90.0 * float(mover.face)
	_torch.rotation_degrees.y = lerpf(_torch.rotation_degrees.y, yaw, minf(1.0, delta * 10.0))
	_torch.rotation_degrees.x = -8.0
	_torch.light_energy = 2.2 * torch_scale * (0.8 + 0.2 * mover.tool.light_radius_mul)


func _update_labels() -> void:
	_name_label.text = display_name
	var pips: String = ""
	if mover.item != null and mover.item.data.grips == 2:
		var n: int = Hud.pace_pips(mover.pace)
		pips = "▮".repeat(n) + "▯".repeat(Hud.PACE_PIPS - n)
	_pace_label.text = pips
	if not bubble.is_empty():
		_bubble_label.text = bubble
	elif talking > 0.05:
		_bubble_label.text = ")))" if talking > 0.5 else "))"
	else:
		_bubble_label.text = ""


# --- outfit ------------------------------------------------------------------


## Rebuilds the outfit meshes; clothes follow the body parts they cover.
func _dress() -> void:
	_geo.clear()
	_outlined.clear()
	_faded = -1.0
	for n: Node in _outfit_root.get_children():
		n.queue_free()
	for part: Node3D in [_torso, _leg_l, _leg_r, _arm_l, _arm_r, _head]:
		for c: Node in part.get_children():
			if c.has_meta(&"cloth"):
				c.queue_free()
	var top: CosmeticData = pieces.get(&"top")
	var bottom: CosmeticData = pieces.get(&"bottom")
	var hat: CosmeticData = pieces.get(&"hat")
	var glasses: CosmeticData = pieces.get(&"glasses")
	var top_col: Color = _cloth(top)
	# Top: chest and sleeves.
	(_torso.get_node(^"Chest") as MeshInstance3D).material_override = _toy(top_col)
	for arm: Node3D in [_arm_l, _arm_r]:
		_cloth_mesh(arm, _capsule(0.047, 0.16), Vector3(0, -0.07, 0), top_col if top == null or top.style != &"vest" else color)
	if top != null:
		_top_details(top, top_col)
	# Bottom: trousers (or skirt / shorts over bare legs).
	var bot_col: Color = _cloth(bottom) if bottom != null else Color(0.2, 0.3, 0.55)
	var style: StringName = bottom.style if bottom != null else &"jeans"
	for leg: Node3D in [_leg_l, _leg_r]:
		var long_legs: bool = style != &"shorts" and style != &"kilt"
		_cloth_mesh(leg, _capsule(0.055, 0.2 if long_legs else 0.1), Vector3(0, -0.1 if long_legs else -0.045, 0), bot_col if long_legs or style == &"shorts" else SKIN)
		if not long_legs:
			_cloth_mesh(leg, _capsule(0.045, 0.14), Vector3(0, -0.15, 0), SKIN)
		if style == &"track":
			_cloth_mesh(leg, _box(Vector3(0.012, 0.19, 0.012)), Vector3(0.055 if leg == _leg_r else -0.055, -0.1, 0), bottom.color2)
		elif style == &"cargo":
			_cloth_mesh(leg, _box(Vector3(0.02, 0.06, 0.07)), Vector3(0.056 if leg == _leg_r else -0.056, -0.09, 0), bottom.color2)
		elif style == &"plaid":
			for y: float in [-0.05, -0.12]:
				_cloth_mesh(leg, _box(Vector3(0.115, 0.01, 0.115)), Vector3(0, y, 0), bottom.color2)
	if style == &"kilt":
		var skirt := _cloth_mesh(_hips, _cone(0.13, 0.2, 0.16), Vector3(0, -0.02, 0), bot_col)
		skirt.scale = Vector3(1, 1, 0.85)
	if hat != null:
		_hat(hat)
	if glasses != null and glasses.style != &"none":
		_glasses(glasses)


func _top_details(top: CosmeticData, col: Color) -> void:
	match top.style:
		&"hoodie":
			_cloth_mesh(_torso, _sphere(0.11), Vector3(0, 0.33, -0.08), col.darkened(0.15)).scale = Vector3(1.2, 0.8, 0.8)
			_cloth_mesh(_torso, _box(Vector3(0.16, 0.06, 0.02)), Vector3(0, 0.08, 0.11), col.darkened(0.12))
		&"overalls":
			(_torso.get_node(^"Chest") as MeshInstance3D).material_override = _toy(top.color2)
			for arm: Node3D in [_arm_l, _arm_r]:
				for c: Node in arm.get_children():
					if c.has_meta(&"cloth"):
						(c as MeshInstance3D).material_override = _toy(top.color2)
			_cloth_mesh(_torso, _box(Vector3(0.2, 0.18, 0.2)), Vector3(0, 0.07, 0.01), col)
			for side: float in [-1.0, 1.0]:
				_cloth_mesh(_torso, _box(Vector3(0.03, 0.14, 0.2)), Vector3(side * 0.07, 0.22, 0.01), col)
		&"stripes":
			for y: float in [0.06, 0.14, 0.22]:
				var ring := _cloth_mesh(_torso, _cylinder(0.133, 0.025), Vector3(0, y, 0), top.color2)
				ring.scale = Vector3(1, 1, 0.8)
		&"vest":
			_cloth_mesh(_torso, _box(Vector3(0.25, 0.26, 0.2)), Vector3(0, 0.12, 0.005), col)
			for y: float in [0.06, 0.14]:
				_cloth_mesh(_torso, _box(Vector3(0.255, 0.02, 0.205)), Vector3(0, y, 0.005), top.color2)
		&"suit":
			_cloth_mesh(_torso, _box(Vector3(0.07, 0.16, 0.02)), Vector3(0, 0.2, 0.105), top.color2)
			_cloth_mesh(_torso, _box(Vector3(0.022, 0.12, 0.01)), Vector3(0, 0.18, 0.118), Color(0.75, 0.15, 0.2))


func _hat(h: CosmeticData) -> void:
	var col: Color = _cloth(h)
	var top := Vector3(0, 0.23, 0)
	match h.style:
		&"cap":
			_cloth_mesh(_head, _hemisphere(0.15), top + Vector3(0, -0.02, 0), col)
			_cloth_mesh(_head, _box(Vector3(0.16, 0.018, 0.12)), top + Vector3(0, -0.02, 0.15), col.darkened(0.2))
		&"beanie":
			_cloth_mesh(_head, _hemisphere(0.155), top + Vector3(0, -0.03, 0), col).scale = Vector3(1, 1.25, 1)
			_cloth_mesh(_head, _cylinder(0.156, 0.05), top + Vector3(0, -0.03, 0), col.darkened(0.15))
			_cloth_mesh(_head, _sphere(0.045), top + Vector3(0, 0.17, 0), h.color2)
		&"hardhat":
			_cloth_mesh(_head, _hemisphere(0.16), top + Vector3(0, -0.02, 0), col)
			_cloth_mesh(_head, _cylinder(0.2, 0.02), top + Vector3(0, -0.02, 0.01), col.darkened(0.1))
			_cloth_mesh(_head, _box(Vector3(0.025, 0.02, 0.3)), top + Vector3(0, 0.13, 0), col.lightened(0.2))
		&"cowboy":
			_cloth_mesh(_head, _cylinder(0.3, 0.02), top + Vector3(0, 0.0, 0), col.darkened(0.12))
			_cloth_mesh(_head, _cone(0.11, 0.13, 0.13), top + Vector3(0, 0.07, 0), col)
			_cloth_mesh(_head, _cylinder(0.132, 0.025), top + Vector3(0, 0.02, 0), h.color2)
		&"tophat":
			_cloth_mesh(_head, _cylinder(0.21, 0.02), top + Vector3(0, 0.0, 0), col)
			_cloth_mesh(_head, _cylinder(0.12, 0.26), top + Vector3(0, 0.13, 0), col)
			_cloth_mesh(_head, _cylinder(0.123, 0.04), top + Vector3(0, 0.04, 0), h.color2)
		&"bucket":
			_cloth_mesh(_head, _cone(0.12, 0.17, 0.12), top + Vector3(0, 0.03, 0), col)
			_cloth_mesh(_head, _cone(0.17, 0.22, 0.03), top + Vector3(0, -0.035, 0), h.color2)


func _glasses(g: CosmeticData) -> void:
	var eye_y: float = 0.15
	match g.style:
		&"round", &"monocle":
			var sides: Array[float] = [-1.0, 1.0]
			if g.style == &"monocle":
				sides = [1.0]
			for side: float in sides:
				var ring := _cloth_mesh(_head, _torus(0.028, 0.036), Vector3(side * 0.05, eye_y, 0.14), g.color)
				ring.rotation.x = PI * 0.5
			if g.style == &"round":
				_cloth_mesh(_head, _box(Vector3(0.03, 0.006, 0.006)), Vector3(0, eye_y, 0.145), g.color)
		&"shades":
			_cloth_mesh(_head, _box(Vector3(0.19, 0.05, 0.02)), Vector3(0, eye_y, 0.14), g.color)
		&"ski":
			_cloth_mesh(_head, _cylinder(0.152, 0.035), Vector3(0, eye_y, 0), g.color)
			_cloth_mesh(_head, _box(Vector3(0.2, 0.07, 0.03)), Vector3(0, eye_y, 0.14), g.color2)
		&"heart":
			for side: float in [-1.0, 1.0]:
				_cloth_mesh(_head, _sphere(0.032), Vector3(side * 0.05, eye_y, 0.145), g.color).scale = Vector3(1, 0.9, 0.4)


# --- helpers -------------------------------------------------------------------


func _cloth(c: CosmeticData) -> Color:
	if c == null:
		return color
	return color if c.player_tint else c.color


func _cloth_mesh(parent: Node3D, mesh: Mesh, at: Vector3, c: Color) -> MeshInstance3D:
	var mi := _mesh(parent, mesh, at, c)
	mi.set_meta(&"cloth", true)
	return mi


func _limb(parent: Node3D, at: Vector3, radius: float, length: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	parent.add_child(pivot)
	_mesh(pivot, _capsule(radius, length), Vector3(0, -length * 0.5, 0), SKIN)
	return pivot


func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.material_override = _toy(c)
	parent.add_child(mi)
	return mi


## The toy material: soft, slightly glossy, with a rim light so figures pop
## out of the dark rooms.
static func _toy(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.55
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.4
	View3D.toon(m)
	return m


func _label(pixel: float, size: int) -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = pixel
	l.font_size = size
	l.outline_size = 8
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.no_depth_test = true
	l.render_priority = 3
	add_child(l)
	return l


static func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = maxf(h, r * 2.0)
	c.radial_segments = 16
	c.rings = 6
	return c


static func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 16
	s.rings = 8
	return s


static func _hemisphere(r: float) -> SphereMesh:
	var s := _sphere(r)
	s.is_hemisphere = true
	s.height = r
	return s


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _cylinder(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 20
	return c


static func _cone(top_r: float, bottom_r: float, h: float) -> CylinderMesh:
	var c := _cylinder(bottom_r, h)
	c.top_radius = top_r
	return c


static func _torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 16
	t.ring_segments = 8
	return t


## Cutaway: fade with the row this view is in (and its own extra alpha).
func _apply_fade(lane: int, extra: float = 0.0) -> void:
	if diorama == null:
		return
	var f: float = maxf(diorama.cut_fade(lane), extra)
	if absf(f - _faded) < 0.01:
		return
	_faded = f
	if _geo.is_empty():
		for g: Node in find_children("*", "GeometryInstance3D", true, false):
			if not (g is Label3D):
				_geo.append(g)
	# The outline goes while the row fades (a hull would show through).
	if _outlined.is_empty():
		_outlined = View3D.outline_targets(self)
	View3D.set_outline(_outlined, View3D.outline(color) if f < 0.05 else null)
	for g: GeometryInstance3D in _geo:
		if is_instance_valid(g):
			g.transparency = f
