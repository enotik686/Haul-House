class_name View3D
extends RefCounted
## The diorama's coordinate rules: the simulation is a flat side view in house
## pixels (x right, y down) with depth lanes; the 3D view puts it on a stage.
## x -> x * S, y -> -y * S, lane -> a depth z (lane 0 in front, deeper lanes
## further from the camera). Everything that bridges sim and 3D goes here.

## Meters (Kenney units) per house pixel: a 140 px sofa is the 0.98 u model.
const S: float = 0.007
## Depth of one row of rooms.
const LANE_DEPTH: float = 1.5
## Bodies and items walk this far in front of a lane's middle (props stand
## behind them along the back wall).
const WALK_Z: float = 0.15

## The style palette ("haunted dollhouse", see docs/roadmap.md): warm lamps
## against a cold blue night; loot yellow; red only for danger.
const NIGHT := Color("1b2340")
const MOON := Color("8fa8ff")
const LAMP := Color("ffb866")
const DAWN := Color("ff9e6b")
const DAWN_LIGHT := Color("ffe2b0")
const LOOT := Color("ffe27a")
const DANGER := Color("ff4a4a")


## Front face of a lane (z of its open side / the wall towards the camera).
static func lane_front(lane: int) -> float:
	return -lane * LANE_DEPTH


static func lane_back(lane: int) -> float:
	return -(lane + 1) * LANE_DEPTH


## Where bodies walk in a lane.
static func lane_z(lane: float) -> float:
	return -(lane + 0.5) * LANE_DEPTH + WALK_Z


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
