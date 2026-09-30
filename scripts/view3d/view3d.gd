class_name View3D
extends RefCounted
## The diorama's coordinate rules: the simulation is a flat side view in house
## pixels (x right, y down) with depth lanes; the 3D view puts it on a stage.
## x -> x * S, y -> -y * S, lane -> a depth z (lane 0 in front, deeper lanes
## further from the camera). Everything that bridges sim and 3D goes here.

## Meters (Kenney units) per house pixel: a 140 px sofa is the 0.98 u model.
const S: float = 0.007
## Depth of one row of rooms (deep enough for furniture behind the walkers).
const LANE_DEPTH: float = 2.4
## Bodies and items walk this far behind a row's open front; furniture stands
## against the back wall and never reaches past PROP_DEPTH from it.
const WALK_FRONT: float = 0.6
const PROP_DEPTH: float = 1.25

## The style palette ("cartoon suburbia at night", see docs/roadmap.md): a
## bright mid-century cartoon (Neighbors: Suburban Warfare) where night is a
## saturated indigo, never black; candy-coloured lamps; loot yellow; red only
## for danger.
const NIGHT := Color("2b3a7a")
const MOON := Color("a8c8ff")
const LAMP := Color("ffc75a")
const DAWN := Color("ff8f6b")
const DAWN_LIGHT := Color("ffe6b8")
const LOOT := Color("ffe14d")
const DANGER := Color("ff4f5e")
## Mid-century pastels for facades, doors, fences and UI: mint, coral, sky,
## butter, lilac, salmon, teal.
const PASTELS: Array[Color] = [Color("9ee6c0"), Color("ff8a7a"), Color("8cc8ff"), Color("ffd966"), Color("c9a8ff"), Color("ffb09e"), Color("3cc8c0")]
## Thick cartoon ink lines (was 0.012 in the dollhouse look).
const INK_WIDTH: float = 0.02


## Front face of a lane (z of its open side / the wall towards the camera).
static func lane_front(lane: int) -> float:
	return -lane * LANE_DEPTH


static func lane_back(lane: int) -> float:
	return -(lane + 1) * LANE_DEPTH


## Where bodies walk in a lane.
static func lane_z(lane: float) -> float:
	return -lane * LANE_DEPTH - WALK_FRONT


## Where a body `depth` (MoverState.depth: 0 walking line .. 1 back wall) into
## its row stands.
static func depth_z(lane: int, depth: float) -> float:
	return lane_z(lane) - depth * (LANE_DEPTH - WALK_FRONT - 0.18)


static func world(p: Vector2, lane: float = 0.0) -> Vector3:
	return Vector3(p.x * S, -p.y * S, lane_z(lane))


## A house-pixel length in meters.
static func m(px: float) -> float:
	return px * S


## A flat color material (the diorama's toy look: matte, a little rough).
static func mat(c: Color, rough: float = 0.85) -> StandardMaterial3D:
	var m3 := StandardMaterial3D.new()
	m3.albedo_color = c
	m3.roughness = rough
	if c.a < 1.0:
		m3.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m3


## A glowing, unlit material (eyes, lamps, windows).
static func glow(c: Color, energy: float = 2.0) -> StandardMaterial3D:
	var m3 := StandardMaterial3D.new()
	m3.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m3.albedo_color = c
	m3.emission_enabled = true
	m3.emission = c
	m3.emission_energy_multiplier = energy
	if c.a < 1.0:
		m3.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m3


## A box mesh instance from min corner to max corner.
static func box(parent: Node3D, from: Vector3, to: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = (to - from).abs()
	mi.mesh = bm
	mi.material_override = material
	mi.position = (from + to) * 0.5
	parent.add_child(mi)
	return mi


static var _outlines: Dictionary[String, ShaderMaterial] = {}


## The shared outline material for a colour and width (see outline.gdshader).
static func outline(c: Color, width: float = INK_WIDTH, energy: float = 1.0) -> ShaderMaterial:
	var key: String = "%s/%.4f/%.2f" % [c.to_html(), width, energy]
	if not _outlines.has(key):
		var m := ShaderMaterial.new()
		m.shader = preload("res://assets/shaders/outline.gdshader")
		m.set_shader_parameter(&"color", c)
		m.set_shader_parameter(&"width", width)
		m.set_shader_parameter(&"energy", energy)
		_outlines[key] = m
	return _outlines[key]


## The meshes under root that get an outline: skips see-through ones (glass,
## eyes, veils) and tiny face details (their hull would ring the face).
## allow_alpha: keep meshes that are opaque but use alpha only to fade in
## (monster bodies).
static func outline_targets(root: Node, min_size: float = 0.07, allow_alpha: bool = false) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.is_queued_for_deletion() or mi.mesh == null or mi.get_aabb().get_longest_axis_size() * _scale_of(mi) < min_size:
			continue
		var m: Material = mi.material_override if mi.material_override != null else mi.get_active_material(0)
		if m is BaseMaterial3D:
			var bm: BaseMaterial3D = m
			if bm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or bm.albedo_color.a < 0.99 \
					or (not allow_alpha and bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
				continue
		out.append(mi)
	return out


## Sets (or clears, with null) the outline on the given meshes.
static func set_outline(targets: Array[MeshInstance3D], m: Material) -> void:
	for mi: MeshInstance3D in targets:
		if is_instance_valid(mi):
			mi.material_overlay = m


## World scale of a node (largest axis), for size checks before it is in the tree.
static func _scale_of(n: Node3D) -> float:
	var s: float = 1.0
	var cur: Node = n
	while cur is Node3D:
		s *= (cur as Node3D).scale.abs()[(cur as Node3D).scale.abs().max_axis_index()]
		cur = cur.get_parent()
	return s


## Toon shading on a material: soft two-tone light, a crisp highlight.
static func toon(m: BaseMaterial3D) -> BaseMaterial3D:
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	return m
