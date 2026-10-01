class_name Item3D
extends Node3D
## A haulable item in the diorama: its model (ItemData.model, or a toy model
## built here for the pieces the kit lacks: piano, aquarium, grandfather clock,
## portrait) fitted to the item's length x height, following the ItemState:
## position, tilt, lane. Held items ride a little higher (in the hands, not
## at the ankles); damage darkens and cracks it; delivered items vanish into
## the van. No gameplay logic.

## Carried items sit this much higher than the sim's hand point.
const HOLD_LIFT: float = 0.16
## Loot shimmer color and strength (pulsing while nobody holds the item).
const SHIMMER := Color(1.0, 0.72, 0.3)
const SHIMMER_MAX: float = 0.12

var item: ItemState
var _model: Node3D
var _lane_z: float = INF
## Set by House: the cutaway fades views in rows in front of the camera's.
var diorama: Diorama
var _geo: Array[GeometryInstance3D] = []
var _faded: float = -1.0
var _lift: float = 0.0
var _shake: float = 0.0
var _last_integrity: float = 100.0
var _mats: Array[StandardMaterial3D] = []
var _base_colors: Array[Color] = []
## Meshes with the yellow loot outline.
var _outlined: Array[MeshInstance3D] = []
## False loot (FalseLoot) shimmers and outlines in this wrong, ghostly violet.
const DECOY := Color(0.72, 0.45, 1.0)
var _decoy_set: bool = false
## Crack overlay (a next_pass on every own material), its wear, and whether a
## loose part already fell off.
var _cracks: ShaderMaterial
var _crack_wear: float = -1.0
var _broken_part: bool = false
## Below this integrity (%) a built model loses a part (a piano leg).
const BREAK_PART_AT: float = 40.0


func setup(p_item: ItemState) -> void:
	item = p_item
	_model = _build_model(item.data)
	add_child(_model)
	_fit(_model, View3D.m(item.data.length), View3D.m(item.data.height))
	# Own copies of the materials so damage tints only this item.
	for g: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = g
		if mi.material_override is StandardMaterial3D:
			mi.material_override = _own(mi.material_override)
			continue
		for s: int in mi.get_surface_override_material_count():
			var src: Material = mi.get_active_material(s)
			if src is StandardMaterial3D:
				mi.set_surface_override_material(s, _own(src))
	_update(0.0)


func _process(delta: float) -> void:
	if item != null:
		_update(delta)


func _update(delta: float) -> void:
	visible = not item.delivered
	if item.delivered:
		return
	var target_z: float = diorama.walk_z(item.base, item.lane, item.depth, int(item.on_stairs)) if diorama != null else View3D.lane_z(item.lane)
	_lane_z = target_z if _lane_z == INF else lerpf(_lane_z, target_z, minf(1.0, delta * 6.0))
	var held: bool = item.is_held()
	_lift = lerpf(_lift, HOLD_LIFT if held else 0.0, minf(1.0, delta * 8.0)) if delta > 0.0 else (HOLD_LIFT if held else 0.0)
	var p: Vector3 = View3D.world(item.center, item.lane)
	position = Vector3(p.x, p.y + _lift, _lane_z - 0.05)
	if item.attached > 0.0:
		# Still hanging from the ceiling (a chandelier being unhooked sways).
		position.y += _hang_height()
	_apply_fade(item.lane)
	rotation.z = -item.angle
	if item.attached > 0.0:
		rotation.z += sin(Time.get_ticks_msec() * 0.004) * (0.05 if item.unhooker < 0 else 0.2)
	# A hit shakes it; integrity darkens it.
	if item.integrity < _last_integrity - 0.5:
		_shake = 0.25
	_last_integrity = item.integrity
	_shake = maxf(0.0, _shake - delta)
	if _shake > 0.0:
		position += Vector3(sin(_shake * 90.0) * 0.02, 0, 0)
	var wear: float = 1.0 - item.integrity / 100.0
	if _cracks != null and absf(wear - _crack_wear) > 0.01:
		_crack_wear = wear
		_cracks.set_shader_parameter(&"wear", wear)
	if not _broken_part and item.integrity < BREAK_PART_AT:
		_broken_part = true
		_drop_part()
	var shimmer: float = 0.0 if held else SHIMMER_MAX * (0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.003 + item.id))
	if item.decoy:
		# Too good to be true: brighter, faster, violet (the tell of false loot).
		shimmer = SHIMMER_MAX * (1.2 + 0.8 * sin(Time.get_ticks_msec() * 0.009))
		if not _decoy_set:
			_decoy_set = true
			for dm: StandardMaterial3D in _mats:
				dm.emission = DECOY
	for i: int in _mats.size():
		_mats[i].albedo_color = _base_colors[i].lerp(Color(0.25, 0.12, 0.1), wear * 0.6)
		_mats[i].emission_energy_multiplier = shimmer


## Scales a model so its box is length wide and height tall (depth follows
## the width), centered on this node.
static func _fit(model: Node3D, length: float, height: float) -> void:
	var box: AABB = Diorama.model_box(model)
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return
	var sx: float = length / box.size.x
	var sy: float = height / box.size.y
	var sz: float = (sx + sy) * 0.5
	model.scale = Vector3(sx, sy, sz) * model.scale
	box = Diorama.model_box(model)
	model.position -= box.get_center()


func _build_model(d: ItemData) -> Node3D:
	var root := Node3D.new()
	var path: String = "res://assets/models/furniture/%s.glb" % d.model
	if not d.model.is_empty() and ResourceLoader.exists(path):
		var n: Node3D = (load(path) as PackedScene).instantiate()
		n.rotation_degrees.y = d.model_turn
		root.add_child(n)
		return root
	match d.id:
		&"piano":
			_piano(root, d.color)
		&"aquarium":
			_aquarium(root)
		&"grandfather_clock":
			_clock(root, d.color)
		&"portrait":
			_portrait(root, d.color)
		&"grand_piano":
			_grand_piano(root, d.color)
		&"chandelier":
			_chandelier(root, d.color)
		&"cursed_doll":
			_doll(root, d.color)
		&"jewel_box":
			_jewel_box(root, d.color)
		&"cat":
			_cat(root, d.color)
		_:
			View3D.box(root, Vector3(-0.5, -0.5, -0.3), Vector3(0.5, 0.5, 0.3), View3D.mat(d.color, 0.7))
	return root


func _piano(root: Node3D, c: Color) -> void:
	var body := View3D.mat(c.darkened(0.4), 0.35)
	View3D.box(root, Vector3(0, 0, 0), Vector3(1.2, 1.0, 0.45), body)
	View3D.box(root, Vector3(0.05, 0.45, 0.45), Vector3(1.15, 0.52, 0.7), body)
	View3D.box(root, Vector3(0.06, 0.52, 0.47), Vector3(1.14, 0.55, 0.68), View3D.mat(Color(0.95, 0.94, 0.9), 0.3))
	for k: int in 18:
		var x: float = 0.1 + k * 0.058
		View3D.box(root, Vector3(x, 0.55, 0.52), Vector3(x + 0.025, 0.575, 0.66), View3D.mat(Color(0.05, 0.05, 0.06), 0.3))
	View3D.box(root, Vector3(0.1, 0.0, 0.45), Vector3(0.16, 0.45, 0.55), body).set_meta(&"breakable", true)
	View3D.box(root, Vector3(1.04, 0.0, 0.45), Vector3(1.1, 0.45, 0.55), body)
	View3D.box(root, Vector3(0.45, 0.7, 0.451), Vector3(0.75, 0.9, 0.46), View3D.glow(Color(0.9, 0.75, 0.4), 0.4))


func _aquarium(root: Node3D) -> void:
	View3D.box(root, Vector3(0, 0, 0), Vector3(1.0, 0.1, 0.5), View3D.mat(Color(0.15, 0.12, 0.1)))
	var glass := View3D.mat(Color(0.6, 0.85, 1.0, 0.25), 0.05)
	View3D.box(root, Vector3(0, 0.1, 0), Vector3(1.0, 0.6, 0.5), glass)
	View3D.box(root, Vector3(0.03, 0.1, 0.03), Vector3(0.97, 0.5, 0.47), View3D.glow(Color(0.2, 0.55, 0.85, 0.55), 0.6))
	for f: Vector3 in [Vector3(0.3, 0.3, 0.25), Vector3(0.65, 0.22, 0.3), Vector3(0.5, 0.38, 0.2)]:
		View3D.box(root, f, f + Vector3(0.08, 0.04, 0.02), View3D.glow(Color(1.0, 0.55, 0.15), 1.2))


func _clock(root: Node3D, c: Color) -> void:
	var wood := View3D.mat(c, 0.5)
	View3D.box(root, Vector3(0, 0, 0), Vector3(0.36, 0.2, 0.3), wood)
	View3D.box(root, Vector3(0.04, 0.2, 0.02), Vector3(0.32, 1.0, 0.28), wood)
	View3D.box(root, Vector3(0, 1.0, 0), Vector3(0.36, 1.4, 0.3), wood)
	View3D.box(root, Vector3(0.06, 1.05, 0.3), Vector3(0.3, 1.3, 0.31), View3D.mat(Color(0.95, 0.92, 0.8), 0.4))
	View3D.box(root, Vector3(0.17, 1.17, 0.31), Vector3(0.19, 1.28, 0.32), View3D.mat(Color(0.1, 0.1, 0.1)))
	var pendulum := View3D.box(root, Vector3(0.15, 0.35, 0.28), Vector3(0.21, 0.75, 0.29), View3D.glow(Color(0.95, 0.75, 0.3), 0.8))
	pendulum.set_meta(&"pendulum", true)


func _portrait(root: Node3D, c: Color) -> void:
	View3D.box(root, Vector3(0, 0, 0), Vector3(0.8, 1.0, 0.06), View3D.mat(Color(0.7, 0.55, 0.2), 0.3))
	View3D.box(root, Vector3(0.08, 0.08, 0.06), Vector3(0.72, 0.92, 0.065), View3D.mat(c.darkened(0.3)))
	# The eyes that follow you.
	for x: float in [0.3, 0.5]:
		View3D.box(root, Vector3(x, 0.6, 0.066), Vector3(x + 0.06, 0.64, 0.07), View3D.glow(Color(1.0, 0.9, 0.5), 1.5))


func _grand_piano(root: Node3D, c: Color) -> void:
	var body := View3D.mat(c, 0.25)
	# A curved case (two boxes), the lid propped open, three legs.
	View3D.box(root, Vector3(0, 0.45, 0), Vector3(1.7, 0.72, 0.8), body)
	View3D.box(root, Vector3(0.9, 0.45, 0.1), Vector3(1.7, 0.72, 0.7), body)
	var lid := View3D.box(root, Vector3(0.1, 0.72, 0.05), Vector3(1.6, 0.74, 0.75), body)
	lid.rotation.x = -0.35
	View3D.box(root, Vector3(0.05, 0.58, 0.8), Vector3(0.75, 0.63, 0.95), View3D.mat(Color(0.95, 0.94, 0.9), 0.3))
	for x: float in [0.12, 1.55]:
		View3D.box(root, Vector3(x, 0.0, 0.3), Vector3(x + 0.08, 0.45, 0.4), body).set_meta(&"breakable", true)
	View3D.box(root, Vector3(0.8, 0.0, 0.1), Vector3(0.88, 0.45, 0.2), body)


func _chandelier(root: Node3D, c: Color) -> void:
	var brass := View3D.mat(c, 0.25)
	View3D.box(root, Vector3(0.1, 0.0, 0.1), Vector3(0.9, 0.06, 0.9), brass)
	View3D.box(root, Vector3(0.45, 0.06, 0.45), Vector3(0.55, 0.7, 0.55), brass)
	for k: int in 6:
		var a: float = TAU * k / 6.0
		var p := Vector3(0.5 + cos(a) * 0.38, 0.06, 0.5 + sin(a) * 0.38)
		View3D.box(root, p + Vector3(-0.03, 0.0, -0.03), p + Vector3(0.03, 0.18, 0.03), View3D.mat(Color(0.95, 0.93, 0.85)))
		View3D.box(root, p + Vector3(-0.015, 0.18, -0.015), p + Vector3(0.015, 0.24, 0.015), View3D.glow(Color(1.0, 0.8, 0.45), 2.5))
		View3D.box(root, p + Vector3(-0.02, -0.12, -0.02), p + Vector3(0.02, -0.02, 0.02), View3D.glow(Color(0.8, 0.9, 1.0, 0.8), 0.6))


func _doll(root: Node3D, c: Color) -> void:
	var dress := View3D.mat(c.darkened(0.2), 0.7)
	View3D.box(root, Vector3(0.2, 0.0, 0.3), Vector3(0.8, 0.55, 0.7), dress)
	View3D.box(root, Vector3(0.28, 0.55, 0.35), Vector3(0.72, 0.95, 0.65), View3D.mat(Color(0.95, 0.88, 0.85), 0.4))
	# Button eyes that glow a little.
	for x: float in [0.38, 0.56]:
		View3D.box(root, Vector3(x, 0.78, 0.65), Vector3(x + 0.07, 0.85, 0.67), View3D.glow(Color(0.9, 0.2, 0.3), 1.5))
	View3D.box(root, Vector3(0.24, 0.9, 0.33), Vector3(0.76, 1.0, 0.67), View3D.mat(Color(0.3, 0.18, 0.12), 0.8))


func _cat(root: Node3D, c: Color) -> void:
	var fur := View3D.mat(c, 0.8)
	View3D.box(root, Vector3(0.1, 0.2, 0.3), Vector3(0.75, 0.6, 0.7), fur)
	View3D.box(root, Vector3(0.7, 0.45, 0.32), Vector3(1.0, 0.8, 0.68), fur)
	for z: float in [0.34, 0.58]:
		View3D.box(root, Vector3(0.8, 0.8, z), Vector3(0.88, 0.95, z + 0.08), fur)
	for x: float in [0.15, 0.6]:
		View3D.box(root, Vector3(x, 0.0, 0.35), Vector3(x + 0.1, 0.22, 0.45), fur)
		View3D.box(root, Vector3(x, 0.0, 0.55), Vector3(x + 0.1, 0.22, 0.65), fur)
	var tail := View3D.box(root, Vector3(-0.3, 0.45, 0.46), Vector3(0.12, 0.52, 0.54), fur)
	tail.rotation.z = 0.5
	for x: float in [0.9, 0.95]:
		View3D.box(root, Vector3(x, 0.62, 0.66), Vector3(x + 0.04, 0.68, 0.69), View3D.glow(Color(0.7, 1.0, 0.4), 2.0))


## How high above its floor a fixed item hangs (just under the ceiling).
func _hang_height() -> float:
	if diorama == null or diorama.layout == null:
		return 1.2
	var l: HouseLayout = diorama.layout
	for s: int in l.floor_y.size():
		if absf(l.floor_y[s] - item.base.y) < 6.0:
			return View3D.m(l.room_height(s) - item.data.height) - 0.15
	return 1.2


## A striking clock chimes: its pendulum swings a few times.
func chime() -> void:
	for n: Node in find_children("*", "MeshInstance3D", true, false):
		if n.has_meta(&"pendulum"):
			var pend: Node3D = n
			var tw: Tween = pend.create_tween()
			for k: int in 6:
				tw.tween_property(pend, ^"rotation:z", 0.35 * (1.0 if k % 2 == 0 else -1.0) * (1.0 - k / 6.0), 0.25)
			tw.tween_property(pend, ^"rotation:z", 0.0, 0.2)


## A badly damaged built model loses a loose part (it drops and fades).
func _drop_part() -> void:
	for n: Node in find_children("*", "MeshInstance3D", true, false):
		if n.has_meta(&"breakable"):
			var part: Node3D = n
			var tw: Tween = part.create_tween()
			tw.tween_property(part, ^"rotation:z", 1.2, 0.35)
			tw.parallel().tween_property(part, ^"position:y", part.position.y - 0.3, 0.35)
			tw.tween_callback(func() -> void: part.visible = false)
			return


## Cutaway: fade with the row this view is in (and its own extra alpha).
func _apply_fade(lane: int, extra: float = 0.0) -> void:
	if diorama == null:
		return
	var f: float = maxf(diorama.cut_fade(lane), extra)
	# Fully opaque or visibly faded, never almost: a half-transparent body
	# draws after its opaque outline hull and the hull paints over it.
	if f < 0.03:
		f = 0.0
	if absf(f - _faded) < 0.01:
		return
	_faded = f
	if _geo.is_empty():
		for g: Node in find_children("*", "GeometryInstance3D", true, false):
			if not (g is Label3D):
				_geo.append(g)
	# Loot reads at a glance: a yellow outline, gone while the row fades.
	if _outlined.is_empty():
		_outlined = View3D.outline_targets(self, 0.03)
	View3D.set_outline(_outlined, View3D.outline(DECOY if item.decoy else View3D.LOOT, 0.008, 0.7) if f <= 0.0 else null)
	for g: GeometryInstance3D in _geo:
		if is_instance_valid(g):
			g.transparency = f


## This item's own copy of a material, set up for wear and the loot shimmer
## (haulables shimmer warmly, decor props do not: loot reads at a glance).
func _own(src: Material) -> StandardMaterial3D:
	var m: StandardMaterial3D = (src as StandardMaterial3D).duplicate()
	if _cracks == null:
		_cracks = ShaderMaterial.new()
		_cracks.shader = preload("res://assets/shaders/cracks.gdshader")
	m.next_pass = _cracks
	View3D.toon(m)
	m.rim_enabled = true
	m.rim = 0.2
	m.emission_enabled = true
	m.emission = SHIMMER
	m.emission_energy_multiplier = 0.0
	_mats.append(m)
	_base_colors.append(m.albedo_color)
	return m


## Shakes the item for a moment (a house event pushing it: FurnitureShove).
func rattle(seconds: float) -> void:
	_shake = maxf(_shake, seconds)


## A jewel box: a lacquered chest with a gold lid band and gems on top.
func _jewel_box(root: Node3D, c: Color) -> void:
	var lacquer := View3D.mat(c, 0.35)
	var gold := View3D.mat(Color(1.0, 0.8, 0.3), 0.25)
	View3D.box(root, Vector3(-0.5, -0.5, -0.35), Vector3(0.5, 0.2, 0.35), lacquer)
	View3D.box(root, Vector3(-0.52, 0.2, -0.37), Vector3(0.52, 0.5, 0.37), lacquer)
	View3D.box(root, Vector3(-0.53, 0.16, -0.38), Vector3(0.53, 0.26, 0.38), gold)
	View3D.box(root, Vector3(-0.08, -0.05, 0.35), Vector3(0.08, 0.15, 0.4), gold)
	for x: float in [-0.25, 0.0, 0.25]:
		View3D.box(root, Vector3(x - 0.06, 0.5, -0.06), Vector3(x + 0.06, 0.6, 0.06), View3D.glow(Color(0.4, 1.0, 0.9) if x == 0.0 else Color(1.0, 0.3, 0.5), 1.5))
