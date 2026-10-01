class_name Diorama
extends Node3D
## The house as a lit dollhouse cut open towards the camera, built from a
## HouseLayout: rooms with wallpaper, floors, lamps and furniture props in rows
## that go deeper into the house, staircases along the back walls, doorways
## between rows, a roof, the yard with trees and the van, a night sky.
##
## Fog of war: a room nobody is in is dark (lamp off, a black veil over its
## open side); a player walking in lights it up. Cutaway: while the camera's
## player is in a deeper row, the rows in front of it fade out so the camera
## looks straight into the room they are in.

const WALL_T: float = 0.06
const SLAB_T: float = 0.12
## Doorway size between rooms of one row and between rows (meters).
const DOOR_W: float = 0.68
const DOOR_H: float = 1.3
## A back-wall door stands open this far (radians, into the room behind).
const DOOR_OPEN: float = 1.75
## How dark an empty room's veil is, and how fast rooms light up / go dark.
## Unlit rooms: dimmed, but the cartoon night still reads (was 0.9).
## How far the stairs reach out from the back wall (m).
const STAIR_DEPTH: float = 0.8
## The roof: shown in the intro and the outro (CameraDirector sets
## roof_shown), faded away while playing: the 3/4 camera looks down through it.
var roof_shown: bool = false
var _roof_node: MeshInstance3D
var _plaque_node: Node3D
var roof_fade: float = 1.0

## Play camera angles (degrees): yaw > 0 turns the view left, < 0 right;
## pitch looks down. The player turns it with the right mouse button held
## (within the limits), the middle button puts it back (House).
const CAM_YAW: float = 0.0
const CAM_PITCH: float = 12.0
const CAM_YAW_LIMIT: float = 15.0
const CAM_PITCH_MIN: float = 5.0
const CAM_PITCH_MAX: float = 25.0
var cam_yaw: float = CAM_YAW
var cam_pitch: float = CAM_PITCH
var _cam_yaw_now: float = CAM_YAW
var _cam_pitch_now: float = CAM_PITCH


## Turns the play camera by (yaw, pitch) degrees, kept within the limits.
func turn_camera(d_yaw: float, d_pitch: float) -> void:
	cam_yaw = clampf(cam_yaw + d_yaw, -CAM_YAW_LIMIT, CAM_YAW_LIMIT)
	cam_pitch = clampf(cam_pitch + d_pitch, CAM_PITCH_MIN, CAM_PITCH_MAX)


func reset_camera() -> void:
	cam_yaw = CAM_YAW
	cam_pitch = CAM_PITCH

const VEIL: float = 0.72
const LIGHT_RATE: float = 3.0
## Cutaway: front rows fade to this.
const CUT_FADE: float = 0.88
## Volumetric fog density in a dark room and a lit one.
const DARK_FOG: float = 0.25
const LIT_FOG: float = 0.02

const FLOORS: Dictionary[StringName, String] = {
	&"planks": "res://assets/textures/old_planks_02_diff.jpg",
	&"worn": "res://assets/textures/wood_floor_worn_diff.jpg",
}
const WALLPAPER: Dictionary[StringName, int] = {
	&"plain": 0, &"stripes": 1, &"damask": 2, &"checks": 3, &"tiles": 4, &"wood": 5,
}

var layout: HouseLayout
var camera: Camera3D
var environment: Environment
var sky_material: ShaderMaterial
var moon: DirectionalLight3D
## The company van in the yard (the outro drives it off).
var van: Node3D
## SettingsManager.quality when the house was built: low / medium / high.
var quality: String = "medium"
## The full-screen overlay (grain, vignette, flash); phase 12 drives it.
var screen_fx: ShaderMaterial
var _cam_attr: CameraAttributesPractical
var _grade: Gradient
var _graded_dawn: float = -1.0

var _lamps: Array[OmniLight3D] = []
var _veils: Array[MeshInstance3D] = []
var _veil_mats: Array[StandardMaterial3D] = []
## Per room: the fog volume (denser while dark) and the dust in the lamp light
## (null on the low preset).
var _fogs: Array[FogMaterial] = []
var _dust: Array[GPUParticles3D] = []
## Per room light multiplier this frame (Mistress dims lights: dim_room()).
var _dim: PackedFloat32Array = PackedFloat32Array()
var _flicker_t: float = 0.0
## Per room: flare this frame (flare_room(), an ambush warning).
var _flare: PackedFloat32Array = PackedFloat32Array()
## The house's power (PowerGrid.light(): 1 = on, low while the fuses are out);
## lamps shine at this share and lit rooms keep part of their veil.
var power_light: float = 1.0
var _power: float = 1.0
## Door leaves in the back-wall doorways: {hinge: Node3D, x: float (m), y: float}.
var _leaves: Array[Dictionary] = []
## Portrait eyes (RoomDecor): {pupils, rest, room}.
var _eyes: Array[Dictionary] = []
## 0..1 per room: how lit it is now (eases towards lit / dark).
var _lit: PackedFloat32Array = PackedFloat32Array()
## Geometry of each lane that fades while the camera looks deeper (lane -> nodes).
var _lane_pieces: Dictionary[int, Array] = {}
## Door leaves: faded only half by the cutaway (the way through stays visible).
var _half_pieces: Dictionary[int, Array] = {}
var _cam_target: Vector3 = Vector3.ZERO
var _cam_lane: float = 0.0
var _materials: Dictionary[String, Material] = {}


func build(p_layout: HouseLayout) -> void:
	layout = p_layout
	quality = SettingsManager.quality
	_environment()
	_ground_and_yard()
	for i: int in layout.rooms.size():
		_room(i)
	for st: StairData in layout.stairs:
		_staircase(st)
	_roof()
	_camera_rig()
	_screen_layer()
	_apply_settings()
	EventBus.settings_changed.connect(_apply_settings)


## Which rooms have somebody in them this frame (indices into layout.rooms),
## where the camera looks, which lane its player is in, how close dawn is.
func update(delta: float, lit_rooms: PackedInt32Array, focus: Vector3, view_lane: float, dawn: float, zoom: float = 1.0) -> void:
	_flicker_t += delta
	_power = move_toward(_power, power_light, delta * 4.0)
	var dark: float = 1.0 - _power
	for i: int in _lit.size():
		var want: float = 1.0 if lit_rooms.has(i) else 0.0
		_lit[i] = move_toward(_lit[i], want, delta * LIGHT_RATE)
		var k: float = _lit[i]
		# A dimmed room flickers: the lamp dips at random before it settles low.
		var dim: float = _dim[i]
		if dim < 0.99:
			dim *= 0.75 + 0.25 * signf(sin(_flicker_t * 23.0 + i * 1.7) + sin(_flicker_t * 7.3 + i))
		_dim[i] = 1.0
		_lamps[i].light_energy = lerpf(0.0, 1.6, k) * dim * _power
		if _fogs[i] != null:
			# Rows faded by the cutaway lose their haze too, or it would hide the room behind.
			var cut: float = clampf(_cam_lane - layout.rooms[i].lane, 0.0, 1.0)
			_fogs[i].density = lerpf(DARK_FOG, LIT_FOG, k) * (1.0 - cut)
			_dust[i].emitting = k > 0.5
		_lamps[i].visible = k > 0.01
		# A flare (something coming out of the walls here): the lamp of a dark
		# room stutters on and off, seen from anywhere.
		if _flare[i] > 0.0:
			_flare[i] = 0.0
			var on: bool = sin(_flicker_t * 31.0 + i) + sin(_flicker_t * 11.0) > 0.4
			_lamps[i].visible = true
			_lamps[i].light_energy = maxf(_lamps[i].light_energy, 1.3 if on else 0.05)
		# Power out: even a room with someone in it stays half veiled.
		_veil_mats[i].albedo_color.a = VEIL * (1.0 - k * (1.0 - 0.6 * dark))
		_veils[i].visible = _veil_mats[i].albedo_color.a > 0.005
	# Cutaway: fade every lane in front of the one the camera looks into.
	_cam_lane = lerpf(_cam_lane, view_lane, minf(1.0, delta * 4.0))
	for lane: int in _lane_pieces:
		var fade: float = clampf(_cam_lane - lane, 0.0, 1.0) * CUT_FADE
		for g: Variant in _lane_pieces[lane]:
			if is_instance_valid(g):
				(g as GeometryInstance3D).transparency = fade
	for lane: int in _half_pieces:
		var half: float = clampf(_cam_lane - lane, 0.0, 1.0) * 0.5
		for g: Variant in _half_pieces[lane]:
			if is_instance_valid(g):
				(g as GeometryInstance3D).transparency = half
	sky_material.set_shader_parameter(&"dawn", dawn)
	environment.ambient_light_energy = lerpf(0.6, 1.0, dawn)
	environment.ambient_light_color = View3D.NIGHT.lerp(View3D.MOON, 0.35).lerp(View3D.DAWN_LIGHT, dawn)
	moon.light_color = View3D.MOON.lerp(View3D.DAWN, dawn)
	moon.light_energy = lerpf(0.35, 0.9, dawn)
	if _roof_node != null:
		roof_fade = move_toward(roof_fade, 0.0 if roof_shown else 1.0, delta * 2.5)
		_roof_node.transparency = roof_fade
		_roof_node.visible = roof_fade < 0.99
	if _plaque_node != null:
		_plaque_node.visible = roof_shown
	# Camera: a 3/4 view from above (like a top-down action game), so walking
	# into the room (W / S) reads on screen as well as walking along it.
	_cam_target = _cam_target.lerp(focus, minf(1.0, delta * 5.0)) if _cam_target != Vector3.ZERO else focus
	var dist: float = 5.4 / zoom
	# The target is already in the row the camera looks into (View3D.world), so
	# the camera keeps the same distance from it in every row.
	var z_shift: float = 0.0
	# Aim at the middle of the room's floor, not the walking line.
	var mid: Vector3 = _cam_target + Vector3(0.0, 0.0, -0.55)
	# Orbit: cam_yaw degrees to the left (the camera stands to the right of the
	# target), cam_pitch degrees looking down; eased.
	# Keep the play space above the plinth; the old aim spent the lower quarter
	# of a 720p frame on the stage instead of the next room or stair.
	var look_at_p: Vector3 = mid + Vector3(0.0, 0.82, z_shift)
	_cam_yaw_now = lerpf(_cam_yaw_now, cam_yaw, minf(1.0, delta * 12.0))
	_cam_pitch_now = lerpf(_cam_pitch_now, cam_pitch, minf(1.0, delta * 12.0))
	var yaw: float = deg_to_rad(_cam_yaw_now)
	var pitch: float = deg_to_rad(_cam_pitch_now)
	camera.position = look_at_p + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	camera.look_at(look_at_p, Vector3.UP)
	# Tilt-shift: sharp around what the camera looks at, blurred edges, so the
	# house reads as a miniature on a table.
	if _cam_attr.dof_blur_far_enabled:
		var focus_d: float = camera.position.distance_to(_cam_target + Vector3(0.0, 0.5, z_shift))
		_cam_attr.dof_blur_far_distance = focus_d + 1.2
		_cam_attr.dof_blur_near_distance = maxf(0.2, focus_d - 1.6)
	# Grading follows the dawn (updated in steps: rebuilding the LUT is not free).
	if absf(dawn - _graded_dawn) > 0.04:
		_set_grade(dawn)


## Called before update(): this (dark) room's lamp stutters red this frame.
func flare_room(room: int) -> void:
	if room >= 0 and room < _flare.size():
		_flare[room] = 1.0


## Called before update(): this room's lamps shine at `scale` this frame
## (the Mistress's light_kill; values under 1 also flicker).
func dim_room(room: int, scale: float) -> void:
	if room >= 0 and room < _dim.size():
		_dim[room] = minf(_dim[room], scale)


## Cool shadows and warm highlights at night; everything warmer at dawn.
func _set_grade(dawn: float) -> void:
	_graded_dawn = dawn
	var warm: float = 0.03 + 0.05 * dawn
	_grade.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	_grade.colors = PackedColorArray([
		Color(0.0, 0.012, 0.05 - 0.03 * dawn),
		Color(0.5 + warm * 0.5, 0.5, 0.5 - warm * 0.5),
		Color(1.0, 1.0 - warm * 0.4, 1.0 - warm * 1.5),
	])


## Graphics switches that can change during a shift (SettingsManager).
## The fog volumes and dust exist only if the house was built above "low".
func _apply_settings() -> void:
	var low: bool = SettingsManager.quality == "low"
	environment.ssao_enabled = not low
	environment.volumetric_fog_enabled = not low and quality != "low"
	var tilt: bool = SettingsManager.tilt_shift and not low
	_cam_attr.dof_blur_far_enabled = tilt
	_cam_attr.dof_blur_near_enabled = tilt
	screen_fx.set_shader_parameter(&"grain", 0.015 if SettingsManager.film_grain else 0.0)


## The overlay between the 3D view and the HUD (layer 10).
func _screen_layer() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_fx = ShaderMaterial.new()
	screen_fx.shader = load("res://assets/shaders/screen_fx.gdshader")
	rect.material = screen_fx
	layer.add_child(rect)


func room_lit(room: int) -> float:
	return _lit[room] if room >= 0 and room < _lit.size() else 1.0


## Registers a node (item, character, prop) as part of a lane for the cutaway.
func add_to_lane(lane: int, node: Node) -> void:
	if not _lane_pieces.has(lane):
		_lane_pieces[lane] = []
	for g: Node in node.find_children("*", "GeometryInstance3D", true, false):
		# Door frames stay solid and leaves fade only half: the way into the next row
		# must be found from a back room too (owner request 2026-09-30).
		if _has_meta_up(g, node, &"no_cut"):
			continue
		if _has_meta_up(g, node, &"half_cut"):
			if not _half_pieces.has(lane):
				_half_pieces[lane] = []
			_half_pieces[lane].append(g)
			continue
		_lane_pieces[lane].append(g)
	if node is GeometryInstance3D:
		_lane_pieces[lane].append(node)


func _has_meta_up(g: Node, root: Node, key: StringName) -> bool:
	var n: Node = g
	while n != null and n != root:
		if n.has_meta(key):
			return true
		n = n.get_parent()
	return false


# --- environment ------------------------------------------------------------


func _environment() -> void:
	var we := WorldEnvironment.new()
	environment = Environment.new()
	sky_material = ShaderMaterial.new()
	sky_material.shader = load("res://assets/shaders/night_sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = View3D.NIGHT.lerp(View3D.MOON, 0.35)
	environment.ambient_light_energy = 0.6
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.1
	environment.glow_enabled = true
	environment.glow_intensity = 0.7
	environment.glow_bloom = 0.08
	# Only lamps, eyes and windows bloom (HDR over 1), not lit walls.
	environment.glow_hdr_threshold = 1.0
	environment.ssao_enabled = quality != "low"
	environment.ssao_radius = 0.6
	environment.ssao_intensity = 1.0
	environment.fog_enabled = true
	environment.fog_light_color = View3D.NIGHT
	environment.fog_density = 0.006
	environment.fog_sky_affect = 0.0
	environment.adjustment_enabled = true
	# Candy colours: the cartoon look wants saturation, not grit.
	environment.adjustment_saturation = 1.35
	# Colour grading LUT (per channel): cool blue shadows, warm highlights.
	_grade = Gradient.new()
	var lut := GradientTexture1D.new()
	lut.gradient = _grade
	lut.width = 128
	environment.adjustment_color_correction = lut
	_set_grade(0.0)
	# Volumetric fog (Forward+): a thin haze everywhere that catches lamp light,
	# moon shafts and the flashlight beam; dark rooms get denser (FogVolume).
	if quality != "low":
		environment.volumetric_fog_enabled = true
		environment.volumetric_fog_density = 0.007
		environment.volumetric_fog_albedo = View3D.MOON.lerp(Color.WHITE, 0.5)
		environment.volumetric_fog_anisotropy = 0.35
		environment.volumetric_fog_length = 24.0
		environment.volumetric_fog_ambient_inject = 0.15
		environment.volumetric_fog_sky_affect = 0.0
	we.environment = environment
	add_child(we)
	moon = DirectionalLight3D.new()
	moon.light_color = View3D.MOON
	moon.light_energy = 0.55
	moon.rotation_degrees = Vector3(-38.0, -30.0, 0.0)
	moon.shadow_enabled = true
	add_child(moon)


## A white picket fence along the front of the lot (the suburban look), with a
## gap for the path to the van and none in front of the house itself.
func _picket_fence(x0: float, x1: float, y: float) -> void:
	var paint := View3D.toon(View3D.mat(Color(0.96, 0.95, 0.9)))
	var gap0: float = View3D.m(layout.van_x() - 150.0) - 0.1
	var gap1: float = View3D.m(layout.house_x1()) + 0.3
	var house0: float = View3D.m(layout.house_x0()) - 0.3
	var spans: Array[Vector2] = [Vector2(x0 + 0.3, gap0), Vector2(gap0 + 1.6, house0), Vector2(gap1, x1 - 0.3)]
	# The pickets are one MultiMesh (one draw call), the rails plain boxes.
	var spots: Array[Vector3] = []
	for span: Vector2 in spans:
		var x: float = span.x
		while span.y - span.x >= 0.4 and x < span.y:
			spots.append(Vector3(x + 0.035, y + 0.18, 0.24))
			x += 0.2
	var picket := BoxMesh.new()
	picket.size = Vector3(0.07, 0.36, 0.04)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = picket
	mm.instance_count = spots.size()
	for i: int in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis(), spots[i]))
	var pickets := MultiMeshInstance3D.new()
	pickets.multimesh = mm
	pickets.material_override = paint
	add_child(pickets)
	for span: Vector2 in spans:
		if span.y - span.x < 0.4:
			continue
		View3D.box(self, Vector3(span.x, y + 0.2, 0.2), Vector3(span.y, y + 0.25, 0.22), paint)
		View3D.box(self, Vector3(span.x, y + 0.08, 0.2), Vector3(span.y, y + 0.12, 0.22), paint)


func _ground_and_yard() -> void:
	var x0: float = View3D.m(layout.van_x() - 1200.0)
	var x1: float = View3D.m(layout.house_x1() + 1200.0)
	var back: float = View3D.lane_back(layout.lanes() - 1) - 6.0
	var y: float = -View3D.m(layout.floor_y[0])
	# A trimmed suburban lawn, bright even at night.
	var grass := View3D.mat(Color(0.22, 0.5, 0.2))
	# The diorama plinth: the house stands on a dark wooden stage whose front
	# edge shows the cut through the ground, like a model on a table.
	var plinth := View3D.mat(Color(0.2, 0.13, 0.1), 0.6)
	View3D.box(self, Vector3(x0, y - 4.0, 0.3), Vector3(x1, y - 0.01, 0.42), plinth)
	var soil := View3D.mat(Color(0.16, 0.11, 0.08))
	View3D.box(self, Vector3(x0, y - 0.55, back), Vector3(x1, y - 0.3, 0.3), soil)
	View3D.box(self, Vector3(x0, y - 0.05, 0.36), Vector3(x1, y + 0.01, 0.44), View3D.mat(Color(0.55, 0.42, 0.25), 0.4))
	View3D.box(self, Vector3(x0, y - 0.3, back), Vector3(x1, y - 0.005, 0.3), grass)
	# A stone path from the van to the front door.
	var path := View3D.mat(Color(0.62, 0.58, 0.54))
	# The yard path: as deep as you can walk there (HouseLayout.YARD_DEPTH).
	var path_back: float = View3D.depth_z(0, HouseLayout.YARD_DEPTH) - 0.12
	View3D.box(self, Vector3(View3D.m(layout.van_x() - 125.0 - layout.yard_extra), y - 0.004, path_back), Vector3(View3D.m(layout.house_x0()), y + 0.002, -0.2), path)
	if not layout.throw_windows_right.is_empty():
		View3D.box(self, Vector3(View3D.m(layout.house_x1()), y - 0.004, path_back), Vector3(View3D.m(layout.back_yard_x1()), y + 0.002, -0.2), path)
	_drop_frame(y, path_back)
	_picket_fence(x0, x1, y)
	for spec: String in layout.yard_props:
		var parts: PackedStringArray = spec.split("@")
		var x: float = float(parts[1])
		var inside: bool = x > layout.house_x0() and x < layout.house_x1()
		var z: float = View3D.lane_back(layout.lanes() - 1) - 1.2 if inside else -View3D.LANE_DEPTH * 0.9
		_model("res://assets/models/nature/%s.glb" % parts[0], Vector3(View3D.m(x), y, z), 1.6, 0.0, self)
	# The van, side on, its back doors towards the house.
	van = _model("res://assets/models/vehicles/van.glb", Vector3(View3D.m(layout.van_x()), y, path_back - VAN_BEHIND), 0.8, 90.0, self)
	if van != null:
		add_to_lane(0, van)


## The van stands this far (m) behind the yard path (its centre).
const VAN_BEHIND: float = 0.75


## The drop frame on the path in front of the van: bring loot and knocked-out
## mates in here (HouseLayout.delivery_zone). A glowing yellow outline and a sign.
func _drop_frame(y: float, path_back: float) -> void:
	var zone: Rect2 = layout.delivery_zone()
	var x0: float = View3D.m(zone.position.x)
	var x1: float = View3D.m(zone.end.x)
	var z0: float = path_back + 0.04
	var z1: float = -0.24
	var line := View3D.glow(View3D.LOOT, 1.6)
	var t: float = 0.05
	View3D.box(self, Vector3(x0, y, z0), Vector3(x1, y + 0.012, z0 + t), line)
	View3D.box(self, Vector3(x0, y, z1 - t), Vector3(x1, y + 0.012, z1), line)
	View3D.box(self, Vector3(x0, y, z0), Vector3(x0 + t, y + 0.012, z1), line)
	View3D.box(self, Vector3(x1 - t, y, z0), Vector3(x1, y + 0.012, z1), line)
	var label := Label3D.new()
	label.text = tr("РАЗГРУЗКА")
	label.font_size = 56
	label.pixel_size = 0.004
	label.modulate = View3D.LOOT
	label.outline_size = 10
	label.rotation_degrees.x = -90.0
	label.position = Vector3((x0 + x1) * 0.5, y + 0.015, (z0 + z1) * 0.5)
	add_child(label)


# --- rooms -------------------------------------------------------------------


func _room(i: int) -> void:
	var r: RoomData = layout.rooms[i]
	var fy: float = -View3D.m(layout.floor_y[r.storey])
	var h: float = View3D.m(layout.room_height(r.storey))
	var x0: float = View3D.m(r.x0)
	var x1: float = View3D.m(r.x1)
	var zf: float = View3D.lane_front(r.lane)
	var zb: float = View3D.lane_back(r.lane)
	var group := Node3D.new()
	group.name = "Room%d" % i
	add_child(group)
	# Floor slabs (minus the stairwell) with their cut edge towards the camera.
	var floor_mat: Material = _floor_material(r.floor_style)
	for span: Vector2 in layout.floor_spans(r.storey, r.lane):
		var a: float = maxf(View3D.m(span.x), x0)
		var b: float = minf(View3D.m(span.y), x1)
		if b - a < 0.01:
			continue
		View3D.box(group, Vector3(a, fy - SLAB_T, zb), Vector3(b, fy, zf), floor_mat)
		View3D.box(group, Vector3(a, fy - SLAB_T, zf - 0.02), Vector3(b, fy, zf + 0.01), _flat("cut", Color(0.13, 0.1, 0.1)))
	# Top storey: a ceiling slab under the roof.
	if r.storey == layout.storeys() - 1:
		View3D.box(group, Vector3(x0, fy + h - SLAB_T * 0.5, zb), Vector3(x1, fy + h + SLAB_T, zf), _textured("ceiling", "res://assets/textures/painted_plaster_wall_diff.jpg", Color(0.45, 0.42, 0.4), 1.0))
	var paper: ShaderMaterial = _wallpaper(r, fy, fy + h)
	# Back wall, with doorways to the row behind.
	var holes: Array[float] = []
	for d: DoorData in layout.doors:
		if d.lane == r.lane and d.storey == r.storey and d.x >= r.x0 and d.x <= r.x1:
			holes.append(View3D.m(d.x))
	_wall_with_holes(group, x0, x1, fy, fy + h - SLAB_T * 0.5, zb, holes, paper)
	for hx: float in holes:
		_door_frame(group, hx, fy, zb)
		_door_leaf(group, hx, fy, zb)
	# Nothing behind: the back wall is an outer wall, faced outside in the
	# facade colour with a lit window (seen in the intro and from the yard).
	if not _room_behind(r):
		var facade: Material = _flat("outer_%s" % layout.facade_color.to_html(), layout.facade_color)
		var outer_top: float = fy + h + (SLAB_T if r.storey == layout.storeys() - 1 else 0.0)
		View3D.box(group, Vector3(x0 - WALL_T, fy, zb - WALL_T), Vector3(x1 + WALL_T, outer_top, zb), facade)
		for k: int in maxi(1, floori((x1 - x0) / 2.2)):
			var wx: float = lerpf(x0, x1, (k + 0.5) / maxi(1, floori((x1 - x0) / 2.2)))
			_outer_window(group, Vector3(wx, fy + h * 0.55, zb - WALL_T - 0.005), true)
	# Window in a back wall with nothing behind it.
	if r.window_at >= 0.0 and not _room_behind(r):
		_window(group, lerpf(x0, x1, r.window_at), fy + h * 0.55, zb + WALL_T + 0.005)
	# Side walls: a doorway to the next room of the row, full at the row ends.
	_side_wall(group, r, x0, fy, h, zf, zb, true, paper)
	_side_wall(group, r, x1, fy, h, zf, zb, false, paper)
	# Room sign.
	var room_sign := Label3D.new()
	room_sign.text = tr(r.name)
	room_sign.font_size = 26
	room_sign.pixel_size = 0.0035
	room_sign.modulate = Color(1.0, 0.9, 0.7, 0.55)
	room_sign.outline_size = 0
	room_sign.position = Vector3((x0 + x1) * 0.5 + 0.35, fy + h - 0.16, zb + WALL_T + 0.01)
	room_sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	group.add_child(room_sign)
	var taken: Array[Vector2] = []
	# Doorways in this room's back wall stay clear (people walk through them;
	# the sim drops the same props, HouseLayout.blocks).
	var door_gaps: Array[Vector2] = []
	for g: Vector2 in layout.door_gaps(r):
		door_gaps.append(Vector2(View3D.m(g.x), View3D.m(g.y)))
	taken.append_array(door_gaps)
	# Props along the back wall.
	for spec: String in r.props:
		var parts: PackedStringArray = spec.split("@")
		var sc: float = float(parts[2]) if parts.size() > 2 else 1.0
		var px: float = View3D.m(r.x0 + float(parts[1]))
		var flat: bool = parts[0].begins_with("rug")
		var node: Node3D = _model("res://assets/models/furniture/%s.glb" % parts[0], Vector3(px, fy, 0.0), sc, 0.0, group)
		if node != null:
			# Kenney models grow from their front-left corner into -z: rugs lie in
			# the middle of the room, the rest stand with their back to the wall.
			var depth: float = model_box(node).size.z
			# Keep deep furniture (bunk beds, wardrobes) off the walkers' line.
			if not flat and depth > View3D.PROP_DEPTH:
				node.scale.z *= View3D.PROP_DEPTH / depth
				depth = View3D.PROP_DEPTH
			node.position.z = (zf + zb) * 0.5 + depth * 0.5 if flat else zb + WALL_T + 0.02 + depth
			if not flat:
				to_wall(node, zb + WALL_T + 0.02)
			# Nothing stands (or lies) over the stairwell: there is no floor there.
			var fb: AABB = model_box(node)
			if not layout.on_floor(r.storey, r.lane, fb.position.x / View3D.S, fb.end.x / View3D.S):
				node.queue_free()
				continue
			if not flat:
				var pb: AABB = model_box(node)
				var blocks: bool = false
				for g: Vector2 in door_gaps:
					blocks = blocks or (pb.position.x < g.y and pb.end.x > g.x)
				if blocks:
					node.queue_free()
					continue
				taken.append(Vector2(pb.position.x, pb.end.x))
	_eyes.append_array(RoomDecor.dress(self, group, i, taken))
	# Lamp: a hanging bulb and its light, both off until someone comes in.
	var lamp := OmniLight3D.new()
	lamp.position = Vector3((x0 + x1) * 0.5, fy + h * 0.78, (zf + zb) * 0.5 + 0.1)
	lamp.light_color = r.lamp if r.lamp.a > 0.0 else View3D.LAMP
	lamp.omni_range = maxf(x1 - x0, h) * 0.95
	lamp.omni_attenuation = 1.2
	lamp.shadow_enabled = true
	lamp.light_energy = 0.0
	lamp.light_volumetric_fog_energy = 0.6
	group.add_child(lamp)
	var bulb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	bulb.mesh = sm
	bulb.material_override = View3D.glow(lamp.light_color, 3.0)
	bulb.position = lamp.position + Vector3(0, 0.02, 0)
	group.add_child(bulb)
	View3D.box(group, lamp.position + Vector3(-0.005, 0.03, -0.005), Vector3(lamp.position.x + 0.005, fy + h, lamp.position.z + 0.005), _flat("cord", Color(0.05, 0.05, 0.05)))
	_lamps.append(lamp)
	_lit.append(0.0)
	_dim.append(1.0)
	_flare.append(0.0)
	_room_air(group, x0, x1, fy, h, zf, zb, lamp.light_color)
	# The veil over the open side.
	var veil := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(x1 - x0, h)
	veil.mesh = qm
	var vm := StandardMaterial3D.new()
	vm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vm.albedo_color = Color(0.01, 0.012, 0.03, VEIL)
	vm.render_priority = 1
	veil.material_override = vm
	veil.position = Vector3((x0 + x1) * 0.5, fy + h * 0.5, zf + 0.02)
	group.add_child(veil)
	_veils.append(veil)
	_veil_mats.append(vm)
	add_to_lane(r.lane, group)


## The air of a room: a fog volume that is thick while the room is dark (the
## fog of war reads as haze, not a flat black), and dust drifting in the lamp
## light while someone is inside. Skipped on the low preset.
func _room_air(group: Node3D, x0: float, x1: float, fy: float, h: float, zf: float, zb: float, lamp_color: Color) -> void:
	if quality == "low":
		_fogs.append(null)
		_dust.append(null)
		return
	var centre := Vector3((x0 + x1) * 0.5, fy + h * 0.5, (zf + zb) * 0.5)
	var size := Vector3(x1 - x0, h, zf - zb)
	var fog := FogVolume.new()
	fog.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	fog.size = size
	fog.position = centre
	var fm := FogMaterial.new()
	fm.density = DARK_FOG
	fm.albedo = View3D.NIGHT
	fm.edge_fade = 0.2
	fog.material = fm
	group.add_child(fog)
	_fogs.append(fm)
	var dust := GPUParticles3D.new()
	dust.amount = 40 if quality == "high" else 20
	dust.lifetime = 7.0
	dust.preprocess = 7.0
	dust.emitting = false
	dust.position = centre
	dust.visibility_aabb = AABB(-size * 0.5, size)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = size * Vector3(0.45, 0.4, 0.3)
	pm.gravity = Vector3(0.0, -0.004, 0.0)
	pm.direction = Vector3(1.0, 0.3, 0.0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.005
	pm.initial_velocity_max = 0.03
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.3
	pm.turbulence_noise_speed_random = 0.2
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	dust.process_material = pm
	var speck := QuadMesh.new()
	speck.size = Vector2(0.012, 0.012)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.vertex_color_use_as_albedo = true
	sm.albedo_color = Color(lamp_color, 0.5)
	speck.material = sm
	dust.draw_pass_1 = speck
	group.add_child(dust)
	_dust.append(dust)


func _room_behind(r: RoomData) -> bool:
	for o: RoomData in layout.rooms:
		if o.lane == r.lane + 1 and o.storey == r.storey and o.x0 < r.x1 and o.x1 > r.x0:
			return true
	return false


func _row_neighbor(r: RoomData, x: float) -> bool:
	for o: RoomData in layout.rooms:
		if o != r and o.lane == r.lane and o.storey == r.storey and (is_equal_approx(o.x1, x) or is_equal_approx(o.x0, x)):
			return true
	return false


func _side_wall(group: Node3D, r: RoomData, x: float, fy: float, h: float, zf: float, zb: float, left: bool, paper: Material) -> void:
	var px: float = r.x0 if left else r.x1
	var inner: bool = _row_neighbor(r, px)
	# The ground floor's front row opens to the yard: the front door.
	var front_door: bool = left and r.storey == 0 and r.lane == 0 and is_equal_approx(r.x0, layout.house_x0())
	# With windows on the far side the ground floor has a back door there too.
	var back_door: bool = not left and r.storey == 0 and r.lane == 0 and is_equal_approx(r.x1, layout.house_x1()) \
			and not layout.throw_windows_right.is_empty()
	# A throw window in the outer wall (HouseLayout.throw_windows[_right]).
	var window: bool = r.lane == 0 and not inner and (
		(left and layout.throw_windows.has(r.storey) and is_equal_approx(r.x0, layout.house_x0()))
		or (not left and layout.throw_windows_right.has(r.storey) and is_equal_approx(r.x1, layout.house_x1())))
	if inner and not left:
		return # the neighbor builds the shared wall
	var t: float = WALL_T * (0.5 if inner else 1.0)
	var xa: float = x - t if left else x
	var xb: float = x + t if left else x + t
	var mat: Material = paper if inner else _flat("outer_%s" % layout.facade_color.to_html(), layout.facade_color)
	# Inner walls stop half a slab under the next floor (no z-fighting strips);
	# outer walls run up through the slab so the shell has no slit between
	# storeys (and over the top ceiling).
	var top_y: float = fy + h - SLAB_T * 0.5
	if not inner:
		top_y = fy + h + (SLAB_T if r.storey == layout.storeys() - 1 else 0.0)
	if inner or front_door or back_door or window:
		var walk: float = View3D.lane_z(r.lane)
		var half: float = DOOR_W * 0.5 if inner else 0.42
		# A window opens from its sill up to WINDOW_H (HouseLayout.SILL_H: a
		# jump clears it, a thrown thing flies out over it).
		var top: float = fy + (View3D.m(HouseLayout.WINDOW_H) if window else DOOR_H)
		var bottom: float = fy + (View3D.m(HouseLayout.SILL_H) if window else 0.0)
		# Between rooms the opening reaches HouseLayout.SIDE_OPEN deep (walkers
		# go round the furniture through it); doors and windows stay narrow.
		var back_edge: float = View3D.depth_z(r.lane, HouseLayout.SIDE_OPEN) if inner else walk - half
		var front_edge: float = walk + 0.45 if inner else walk + half
		View3D.box(group, Vector3(xa, fy, zb), Vector3(xb, top_y, back_edge), mat)
		View3D.box(group, Vector3(xa, fy, front_edge), Vector3(xb, top_y, zf), mat)
		View3D.box(group, Vector3(xa, top, back_edge), Vector3(xb, top_y, front_edge), mat)
		if bottom > fy:
			View3D.box(group, Vector3(xa, fy, back_edge), Vector3(xb, bottom, front_edge), mat)
		if window:
			_window_frame(group, x, bottom, top, walk, half, left)
		elif front_door or back_door:
			_outer_door(group, x, fy, walk, half, left)
	else:
		View3D.box(group, Vector3(xa, fy, zb), Vector3(xb, top_y, zf), mat)
		if not inner:
			var out: float = -1.0 if left else 1.0
			_outer_window(group, Vector3(x + out * (WALL_T + 0.002), fy + h * 0.55, (zf + zb) * 0.5), false, out)


## A door in an outer wall: a frame, the leaf swung open outwards against the
## wall, a step and a little porch light.
func _outer_door(group: Node3D, x: float, fy: float, walk: float, half: float, left: bool) -> void:
	var out: float = -1.0 if left else 1.0
	var wood := _flat("frame", Color(0.36, 0.24, 0.16))
	var face: float = x + out * (WALL_T + 0.005)
	for z: float in [walk - half, walk + half]:
		View3D.box(group, Vector3(face - 0.04, fy, z - 0.05), Vector3(face + 0.04, fy + DOOR_H + 0.05, z + 0.05), wood)
	View3D.box(group, Vector3(face - 0.04, fy + DOOR_H, walk - half - 0.05), Vector3(face + 0.04, fy + DOOR_H + 0.08, walk + half + 0.05), wood)
	# The leaf, hinged at the back post, swung out flat along the facade.
	var leaf := _flat("door_leaf", Color(0.42, 0.28, 0.18))
	var lx: float = face + out * 0.02
	View3D.box(group, Vector3(minf(lx, lx + out * 0.04), fy, walk - half - 2.0 * half + 0.02), Vector3(maxf(lx, lx + out * 0.04), fy + DOOR_H - 0.03, walk - half - 0.02), leaf)
	View3D.box(group, Vector3(minf(lx, lx + out * 0.07), fy + DOOR_H * 0.48, walk - half - 2.0 * half + 0.1), Vector3(maxf(lx, lx + out * 0.07), fy + DOOR_H * 0.53, walk - half - 2.0 * half + 0.16), _flat("knob", Color(0.8, 0.65, 0.3)))
	# A step outside and a lamp over the door.
	View3D.box(group, Vector3(minf(x, x + out * 0.45), fy - 0.02, walk - half - 0.08), Vector3(maxf(x, x + out * 0.45), fy + 0.05, walk + half + 0.08), _flat("step", Color(0.62, 0.6, 0.58)))
	var lamp_pos := Vector3(face + out * 0.06, fy + DOOR_H + 0.22, walk + half + 0.18)
	View3D.box(group, lamp_pos - Vector3(0.05, 0.07, 0.05), lamp_pos + Vector3(0.05, 0.07, 0.05), View3D.glow(View3D.LAMP, 2.0))


## The frame of a throw window: a sill, posts, a lintel, a cross bar of the
## open casement and shutters folded back against the facade.
func _window_frame(group: Node3D, x: float, bottom: float, top: float, walk: float, half: float, left: bool) -> void:
	var out: float = -1.0 if left else 1.0
	var wood := _flat("wframe", Color(0.92, 0.9, 0.85))
	var face: float = x + out * (WALL_T + 0.005)
	for z: float in [walk - half, walk + half]:
		View3D.box(group, Vector3(face - 0.04, bottom, z - 0.05), Vector3(face + 0.04, top, z + 0.05), wood)
	View3D.box(group, Vector3(face - 0.04, top - 0.02, walk - half - 0.05), Vector3(face + 0.04, top + 0.06, walk + half + 0.05), wood)
	# The sill sticks out a little.
	View3D.box(group, Vector3(minf(x, face + out * 0.1), bottom - 0.04, walk - half - 0.08), Vector3(maxf(x, face + out * 0.1), bottom + 0.01, walk + half + 0.08), wood)
	var shutter := _flat("shutter", Color(0.3, 0.42, 0.34))
	for side: float in [-1.0, 1.0]:
		var z0: float = walk + side * (half + 0.05)
		View3D.box(group, Vector3(minf(face, face + out * 0.03), bottom + 0.02, minf(z0, z0 + side * 0.42)), Vector3(maxf(face, face + out * 0.03), top - 0.02, maxf(z0, z0 + side * 0.42)), shutter)


func _wall_with_holes(group: Node3D, x0: float, x1: float, y0: float, y1: float, z: float, holes: Array[float], mat: Material) -> void:
	holes.sort()
	var cur: float = x0
	for hx: float in holes:
		var a: float = hx - DOOR_W * 0.5
		var b: float = hx + DOOR_W * 0.5
		if a > cur:
			View3D.box(group, Vector3(cur, y0, z), Vector3(a, y1, z + WALL_T), mat)
		View3D.box(group, Vector3(a, y0 + DOOR_H, z), Vector3(b, y1, z + WALL_T), mat)
		cur = b
	if cur < x1:
		View3D.box(group, Vector3(cur, y0, z), Vector3(x1, y1, z + WALL_T), mat)


## A door in a back-wall doorway: shut, it swings open into the room behind
## when somebody comes near (update_doors); a house creak can slam it.
func _door_leaf(group: Node3D, x: float, fy: float, z: float) -> void:
	var hinge := Node3D.new()
	hinge.position = Vector3(x - DOOR_W * 0.5, fy, z)
	hinge.rotation.y = 0.0
	hinge.set_meta(&"half_cut", true)
	group.add_child(hinge)
	var wood := _flat("door_leaf", Color(0.42, 0.28, 0.18))
	View3D.box(hinge, Vector3(0.0, 0.0, -0.015), Vector3(DOOR_W, DOOR_H - 0.02, 0.015), wood)
	View3D.box(hinge, Vector3(DOOR_W - 0.1, DOOR_H * 0.48, 0.015), Vector3(DOOR_W - 0.06, DOOR_H * 0.52, 0.035), _flat("knob", Color(0.8, 0.65, 0.3)))
	_leaves.append({"hinge": hinge, "x": x, "y": fy})


## Opens the doors somebody (feet in world space) is near and closes the
## others, swinging.
func update_doors(bodies: PackedVector3Array, delta: float) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	for leaf: Dictionary in _leaves:
		if leaf.get("jam", false) or leaf.get("rattle", false):
			# A jammed door (DoorJam) stays shut, rattling while it is about to jam.
			var hj: Node3D = leaf["hinge"]
			hj.rotation.y = 0.05 * sin(now * 40.0) if leaf.get("rattle", false) else 0.0
			continue
		if float(leaf.get("busy", 0.0)) > now:
			continue
		var hinge: Node3D = leaf["hinge"]
		var z: float = hinge.global_position.z
		var near: bool = false
		for p: Vector3 in bodies:
			if absf(p.y - float(leaf["y"])) < 0.5 and absf(p.x - float(leaf["x"])) < 0.8 and absf(p.z - z) < 1.3:
				near = true
				break
		hinge.rotation.y = move_toward(hinge.rotation.y, DOOR_OPEN if near else 0.0, delta * 5.0)


## Slams the door nearest to a house point (a creak) shut for a moment.
## Returns where, or Vector3.INF when the house has no such door.
func slam_door_near(at: Vector2) -> Vector3:
	var p: Vector3 = View3D.world(at)
	var best: Dictionary = {}
	var best_d: float = INF
	for leaf: Dictionary in _leaves:
		var d: float = absf(leaf["x"] - p.x) + absf(leaf["y"] - p.y) * 3.0
		if d < best_d:
			best_d = d
			best = leaf
	if best.is_empty():
		return Vector3.INF
	var hinge: Node3D = best["hinge"]
	best["busy"] = Time.get_ticks_msec() / 1000.0 + 1.6
	var tw: Tween = hinge.create_tween()
	tw.tween_property(hinge, ^"rotation:y", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(hinge, ^"rotation:y", 0.06, 0.08)
	tw.tween_property(hinge, ^"rotation:y", 0.0, 0.08)
	tw.tween_interval(0.9)
	tw.tween_property(hinge, ^"rotation:y", DOOR_OPEN, 1.2).set_trans(Tween.TRANS_SINE)
	return hinge.global_position


## Portrait eyes follow the nearest of these points (movers), in lit rooms.
func watch(points: PackedVector3Array) -> void:
	if points.is_empty():
		return
	for e: Dictionary in _eyes:
		if room_lit(e["room"]) < 0.3:
			continue
		var pupils: Array = e["pupils"]
		var rest: Array = e["rest"]
		var target: Vector3 = points[0]
		for q: Vector3 in points:
			if q.distance_squared_to(rest[0]) < target.distance_squared_to(rest[0]):
				target = q
		for k: int in pupils.size():
			var r0: Vector3 = rest[k]
			var dir := Vector2(target.x - r0.x, target.y + 0.5 - r0.y).limit_length(1.0)
			(pupils[k] as Node3D).position = r0 + Vector3(dir.x * 0.008, dir.y * 0.006, 0.0)


## The brass plate on the plinth's front: the house's name in its colour.
func plaque(text: String, accent: Color) -> void:
	var y: float = -View3D.m(layout.floor_y[0])
	var cx: float = (View3D.m(layout.house_x0()) + View3D.m(layout.house_x1())) * 0.5
	_plaque_node = Node3D.new()
	_plaque_node.name = "HousePlaque"
	add_child(_plaque_node)
	var brass := View3D.mat(Color(0.72, 0.56, 0.26), 0.3)
	brass.metallic = 0.8
	View3D.box(_plaque_node, Vector3(cx - 0.9, y - 0.42, 0.42), Vector3(cx + 0.9, y - 0.12, 0.445), brass)
	View3D.box(_plaque_node, Vector3(cx - 0.86, y - 0.39, 0.445), Vector3(cx + 0.86, y - 0.15, 0.448), View3D.mat(accent.darkened(0.35), 0.5))
	var label := Label3D.new()
	label.text = text
	label.font_size = 48
	# Fit the full translated title inside the brass plate at 720p.
	label.pixel_size = minf(0.0035, 1.64 / maxf(1.0, text.length() * 48.0 * 0.56))
	label.modulate = Color(1.0, 0.86, 0.55)
	label.outline_size = 0
	label.position = Vector3(cx, y - 0.27, 0.452)
	_plaque_node.add_child(label)


## Instances a furniture (or any) model at a floor point for room decor.
func place_model(path: String, at: Vector3, scale_mul: float, parent: Node3D) -> Node3D:
	return _model(path, at, scale_mul, 0.0, parent)


func _door_frame(group: Node3D, x: float, fy: float, z: float) -> void:
	var wood := _flat("frame", Color(0.36, 0.24, 0.16))
	var a: float = x - DOOR_W * 0.5
	var b: float = x + DOOR_W * 0.5
	View3D.box(group, Vector3(a - 0.05, fy, z + WALL_T), Vector3(a, fy + DOOR_H + 0.05, z + WALL_T + 0.03), wood).set_meta(&"no_cut", true)
	View3D.box(group, Vector3(b, fy, z + WALL_T), Vector3(b + 0.05, fy + DOOR_H + 0.05, z + WALL_T + 0.03), wood).set_meta(&"no_cut", true)
	View3D.box(group, Vector3(a - 0.05, fy + DOOR_H, z + WALL_T), Vector3(b + 0.05, fy + DOOR_H + 0.06, z + WALL_T + 0.03), wood).set_meta(&"no_cut", true)


func _window(group: Node3D, x: float, y: float, z: float) -> void:
	var w: float = 0.5
	var h: float = 0.62
	var glass := View3D.glow(Color(0.35, 0.45, 0.8), 0.9)
	View3D.box(group, Vector3(x - w * 0.5, y - h * 0.5, z), Vector3(x + w * 0.5, y + h * 0.5, z + 0.005), glass)
	var frame := _flat("wframe", Color(0.85, 0.83, 0.78))
	View3D.box(group, Vector3(x - w * 0.5 - 0.04, y - h * 0.5 - 0.04, z), Vector3(x + w * 0.5 + 0.04, y - h * 0.5, z + 0.03), frame)
	View3D.box(group, Vector3(x - w * 0.5 - 0.04, y + h * 0.5, z), Vector3(x + w * 0.5 + 0.04, y + h * 0.5 + 0.04, z + 0.03), frame)
	View3D.box(group, Vector3(x - w * 0.5 - 0.04, y - h * 0.5, z), Vector3(x - w * 0.5, y + h * 0.5, z + 0.03), frame)
	View3D.box(group, Vector3(x + w * 0.5, y - h * 0.5, z), Vector3(x + w * 0.5 + 0.04, y + h * 0.5, z + 0.03), frame)
	View3D.box(group, Vector3(x - 0.015, y - h * 0.5, z), Vector3(x + 0.015, y + h * 0.5, z + 0.02), frame)
	View3D.box(group, Vector3(x - w * 0.5, y - 0.015, z), Vector3(x + w * 0.5, y + 0.015, z + 0.02), frame)
	# Moonlight falling in.
	var spot := SpotLight3D.new()
	spot.light_color = View3D.MOON
	spot.light_energy = 0.8
	# A visible moon shaft in the haze; shadows only on high.
	spot.light_volumetric_fog_energy = 2.0
	spot.shadow_enabled = quality == "high"
	spot.spot_range = 3.0
	spot.spot_angle = 30.0
	spot.position = Vector3(x, y + 0.2, z + 0.1)
	spot.rotation_degrees = Vector3(-35.0, 0.0, 0.0)
	group.add_child(spot)


# --- stairs and roof ---------------------------------------------------------


func _staircase(st: StairData) -> void:
	var group := Node3D.new()
	group.name = "Stairs"
	add_child(group)
	var a := Vector2(View3D.m(st.x_bottom), -View3D.m(layout.floor_y[st.storey]))
	var b := Vector2(View3D.m(st.x_top), -View3D.m(layout.floor_y[st.storey + 1]))
	var steps: int = maxi(4, roundi((b.y - a.y) / 0.12))
	var zb: float = View3D.lane_back(st.lane) + WALL_T
	var zf: float = zb + STAIR_DEPTH
	var wood := _flat("stairs", Color(0.5, 0.34, 0.22))
	var dark := _flat("stairs_side", Color(0.3, 0.2, 0.14))
	for k: int in steps:
		var t0: float = float(k) / steps
		var t1: float = float(k + 1) / steps
		var xa: float = lerpf(a.x, b.x, t0)
		var xb: float = lerpf(a.x, b.x, t1)
		var top: float = lerpf(a.y, b.y, t1)
		View3D.box(group, Vector3(minf(xa, xb), top - 0.05, zb), Vector3(maxf(xa, xb), top, zf), wood)
		View3D.box(group, Vector3(minf(xa, xb), a.y, zb), Vector3(maxf(xa, xb), top - 0.05, zb + 0.08), dark)
	# Banister on the open side.
	var rail := _flat("rail", Color(0.28, 0.18, 0.12))
	for k: int in range(0, steps + 1, 3):
		var t: float = float(k) / steps
		var p := Vector2(lerpf(a.x, b.x, t), lerpf(a.y, b.y, t))
		View3D.box(group, Vector3(p.x - 0.015, p.y, zf - 0.04), Vector3(p.x + 0.015, p.y + 0.5, zf - 0.01), rail)
	var mid := (a + b) * 0.5 + Vector2(0, 0.5)
	var rail_bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(a.distance_to(b), 0.04, 0.04)
	rail_bar.mesh = bm
	rail_bar.material_override = rail
	rail_bar.position = Vector3(mid.x, mid.y, zf - 0.025)
	rail_bar.rotation.z = atan2(b.y - a.y, b.x - a.x)
	group.add_child(rail_bar)
	# Upstairs: a waist-high railing on each edge of the stairwell where there
	# is floor beside it, from the front of the row back to where the flight
	# is reached (HouseLayout.RAIL_H: a jump clears it).
	var up_y: float = b.y
	var rail_h: float = View3D.m(HouseLayout.RAIL_H)
	var z_front: float = View3D.lane_front(st.lane) - 0.06
	var z_back: float = View3D.depth_z(st.lane, HouseLayout.STAIR_BAND - 0.12)
	for edge: float in [minf(st.x_bottom, st.x_top), maxf(st.x_bottom, st.x_top)]:
		var has_floor: bool = false
		for span: Vector2 in layout.floor_spans(st.storey + 1, st.lane):
			has_floor = has_floor or is_equal_approx(span.x, edge) or is_equal_approx(span.y, edge)
		if not has_floor:
			continue
		var ex: float = View3D.m(edge)
		var n: int = maxi(2, ceili((z_front - z_back) / 0.3))
		for k: int in n + 1:
			var z: float = lerpf(z_front, z_back, float(k) / n)
			View3D.box(group, Vector3(ex - 0.02, up_y, z - 0.02), Vector3(ex + 0.02, up_y + rail_h, z + 0.02), rail)
		View3D.box(group, Vector3(ex - 0.035, up_y + rail_h - 0.03, z_back - 0.02), Vector3(ex + 0.035, up_y + rail_h + 0.02, z_front + 0.02), rail)
	add_to_lane(st.lane, group)


func _roof() -> void:
	var top: int = layout.storeys() - 1
	var y: float = -View3D.m(layout.floor_y[top]) + View3D.m(layout.room_height(top)) + SLAB_T
	var x0: float = View3D.m(layout.house_x0()) - 0.2
	var x1: float = View3D.m(layout.house_x1()) + 0.2
	var zf: float = 0.25
	var zb: float = View3D.lane_back(layout.lanes() - 1) - 0.25
	var ridge: float = y + (zf - zb) * 0.45
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mid: float = (zf + zb) * 0.5
	var quads: Array = [
		[Vector3(x0, y, zf), Vector3(x1, y, zf), Vector3(x1, ridge, mid), Vector3(x0, ridge, mid)],
		[Vector3(x1, y, zb), Vector3(x0, y, zb), Vector3(x0, ridge, mid), Vector3(x1, ridge, mid)],
	]
	for q: Array in quads:
		st.add_vertex(q[0])
		st.add_vertex(q[1])
		st.add_vertex(q[2])
		st.add_vertex(q[0])
		st.add_vertex(q[2])
		st.add_vertex(q[3])
	for side: float in [x0, x1]:
		st.add_vertex(Vector3(side, y, zf))
		st.add_vertex(Vector3(side, ridge, mid))
		st.add_vertex(Vector3(side, y, zb))
	st.generate_normals()
	var roof := MeshInstance3D.new()
	roof.mesh = st.commit()
	roof.material_override = _textured("roof", "res://assets/textures/roof_tiles_14_diff.jpg", layout.roof_color.lightened(0.35), 1.2)
	add_child(roof)
	_roof_node = roof
	# A chimney.
	View3D.box(self, Vector3(x1 - 1.0, y, mid - 0.2), Vector3(x1 - 0.7, ridge + 0.4, mid + 0.1), _textured("brick", "res://assets/textures/brick_wall_001_diff.jpg", Color(0.8, 0.7, 0.7), 2.0))


func _camera_rig() -> void:
	camera = Camera3D.new()
	_cam_attr = CameraAttributesPractical.new()
	_cam_attr.dof_blur_far_transition = 3.0
	_cam_attr.dof_blur_near_transition = 1.2
	_cam_attr.dof_blur_amount = 0.06
	camera.attributes = _cam_attr
	camera.fov = 40.0
	camera.near = 0.1
	camera.far = 200.0
	add_child(camera)
	camera.make_current()


# --- materials and models ----------------------------------------------------


func _flat(key: String, c: Color) -> Material:
	if not _materials.has(key):
		_materials[key] = View3D.mat(c)
	return _materials[key]


func _floor_material(kind: StringName) -> Material:
	var key: String = "floor_" + String(kind)
	if _materials.has(key):
		return _materials[key]
	var m3 := StandardMaterial3D.new()
	m3.roughness = 0.8
	if FLOORS.has(kind):
		m3.albedo_texture = load(FLOORS[kind])
		m3.uv1_triplanar = true
		m3.uv1_world_triplanar = true
		m3.uv1_scale = Vector3(0.9, 0.9, 0.9)
		m3.albedo_color = Color(0.8, 0.72, 0.66)
	else:
		# Tiles: a checker via the wallpaper shader would be overkill: two tones.
		m3.albedo_color = Color(0.62, 0.62, 0.6)
	_materials[key] = m3
	return m3


func _wallpaper(r: RoomData, floor_y: float, ceil_y: float) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load("res://assets/shaders/wallpaper.gdshader")
	sm.set_shader_parameter(&"wall_color", r.wall_color)
	sm.set_shader_parameter(&"accent", r.accent)
	sm.set_shader_parameter(&"pattern", WALLPAPER.get(r.wallpaper, 0))
	sm.set_shader_parameter(&"floor_y", floor_y)
	sm.set_shader_parameter(&"ceil_y", ceil_y)
	return sm


## Instances a model at a floor point; rot_y in degrees. Returns null if missing.
func _model(path: String, at: Vector3, scale_mul: float, rot_y: float, parent: Node3D) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = load(path)
	var n: Node3D = scene.instantiate()
	n.position = at
	n.rotation_degrees.y = rot_y
	n.scale = Vector3.ONE * scale_mul
	parent.add_child(n)
	return n


## Bounding box of a model in its parent's space (scale and rotation included).
static func model_box(root: Node3D) -> AABB:
	var box := AABB()
	var first: bool = true
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node
		var t: Transform3D = Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != root.get_parent() and cur is Node3D:
			t = (cur as Node3D).transform * t
			cur = cur.get_parent()
		var b: AABB = t * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


## How faded things in `lane` are right now (the cutaway), 0 = solid.
## Depth a body at `feet` walks at: the row's walking line, or the staircase's
## middle while it is on the stairs (they stand along the back wall, so a
## climber moves back onto them instead of floating in front).
func walk_z(feet: Vector2, lane: int, depth: float = 0.0, on_stairs: int = -1) -> float:
	# In the yard, walk along the camera-facing side of the van. The vehicle
	# fills the normal walking depth and otherwise hides movers up to the head.
	if lane == 0 and absf(feet.y - layout.floor_y[0]) < 50.0:
		var van_distance: float = absf(feet.x - layout.van_x())
		if van_distance < 300.0:
			return View3D.depth_z(lane, depth) + 1.0 * (1.0 - smoothstep(150.0, 300.0, van_distance))
	for st: StairData in layout.stairs:
		if st.lane != lane:
			continue
		var x0: float = minf(st.x_bottom, st.x_top)
		var x1: float = maxf(st.x_bottom, st.x_top)
		if feet.x < x0 or feet.x > x1:
			continue
		var t: float = (feet.x - st.x_bottom) / (st.x_top - st.x_bottom)
		var y: float = lerpf(layout.floor_y[st.storey], layout.floor_y[st.storey + 1], t)
		# On the flight (not on the floor under it or the floor above).
		# on_stairs: 1 / 0 = the sim says so (movers, items), -1 = by height.
		if on_stairs == 0:
			break
		if on_stairs == 1 or absf(feet.y - y) < 14.0 and feet.y < layout.floor_y[st.storey] - 3.0 and feet.y > layout.floor_y[st.storey + 1] + 3.0:
			return View3D.lane_back(lane) + WALL_T + STAIR_DEPTH * 0.5
	return View3D.depth_z(lane, depth)


func cut_fade(lane: int) -> float:
	return clampf(_cam_lane - lane, 0.0, 1.0) * CUT_FADE


## A world-mapped textured material (roof tiles, bricks, plaster), tinted.
func _textured(key: String, path: String, tint: Color, uv_scale: float) -> Material:
	if _materials.has(key):
		return _materials[key]
	var m3 := StandardMaterial3D.new()
	m3.albedo_texture = load(path)
	m3.albedo_color = tint
	m3.uv1_triplanar = true
	m3.uv1_world_triplanar = true
	m3.uv1_scale = Vector3.ONE * uv_scale
	m3.roughness = 0.9
	m3.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[key] = m3
	return m3


## The door leaf of the doorway at a house point jams shut (`on`) or rattles
## before it does (`warn`); boards cross it while jammed (House, DoorJam).
func jam_door(at: Vector2, lane: int, on: bool, warn: bool) -> void:
	var p: Vector3 = View3D.world(at, lane)
	var best: Dictionary = {}
	var best_d: float = 0.6
	for leaf: Dictionary in _leaves:
		var d: float = absf(float(leaf["x"]) - p.x) + absf(float(leaf["y"]) - p.y) * 3.0
		if d < best_d:
			best_d = d
			best = leaf
	if best.is_empty():
		return
	best["jam"] = on
	best["rattle"] = warn
	var hinge: Node3D = best["hinge"]
	var boards: Node3D = hinge.get_node_or_null(^"Boards")
	if on and boards == null:
		boards = Node3D.new()
		boards.name = "Boards"
		hinge.add_child(boards)
		var plank := _flat("jam_plank", Color(0.62, 0.45, 0.28))
		for s: float in [-1.0, 1.0]:
			var b: MeshInstance3D = View3D.box(boards, Vector3(-0.05, -0.05, 0.02), Vector3(DOOR_W + 0.05, 0.05, 0.05), plank)
			b.position = Vector3(DOOR_W * 0.5, DOOR_H * 0.5, 0.035)
			b.rotation.z = s * 0.9
	if boards != null:
		boards.visible = on


## Puts a model's back face on the wall at `wall_z` (its real bounding box,
## whatever its origin: some Kenney models are not modelled from a corner).
static func to_wall(n: Node3D, wall_z: float) -> void:
	n.position.z += wall_z - model_box(n).position.z


## A plain window on an outer wall, seen from outside: warm glass, a white
## frame and a cross. `on_z`: on a wall facing -z (the back); else on a side
## wall facing along x (`at.x` is its outer face, `side` -1 left / 1 right).
func _outer_window(group: Node3D, at: Vector3, on_z: bool, side: float = 1.0) -> void:
	var w: float = 0.55
	var h: float = 0.65
	var glass := View3D.glow(Color(1.0, 0.8, 0.45), 0.7)
	var frame := _flat("wframe", Color(0.92, 0.9, 0.85))
	if on_z:
		View3D.box(group, Vector3(at.x - w * 0.5, at.y - h * 0.5, at.z - 0.01), Vector3(at.x + w * 0.5, at.y + h * 0.5, at.z), glass)
		for r: Array in [[-w * 0.5 - 0.05, -h * 0.5 - 0.05, w * 0.5 + 0.05, -h * 0.5], [-w * 0.5 - 0.05, h * 0.5, w * 0.5 + 0.05, h * 0.5 + 0.05],
				[-w * 0.5 - 0.05, -h * 0.5, -w * 0.5, h * 0.5], [w * 0.5, -h * 0.5, w * 0.5 + 0.05, h * 0.5], [-0.015, -h * 0.5, 0.015, h * 0.5], [-w * 0.5, -0.015, w * 0.5, 0.015]]:
			View3D.box(group, Vector3(at.x + r[0], at.y + r[1], at.z - 0.035), Vector3(at.x + r[2], at.y + r[3], at.z), frame)
		return
	var x0: float = minf(at.x, at.x + side * 0.01)
	var x1: float = maxf(at.x, at.x + side * 0.01)
	View3D.box(group, Vector3(x0, at.y - h * 0.5, at.z - w * 0.5), Vector3(x1, at.y + h * 0.5, at.z + w * 0.5), glass)
	var fx0: float = minf(at.x, at.x + side * 0.035)
	var fx1: float = maxf(at.x, at.x + side * 0.035)
	for r: Array in [[-w * 0.5 - 0.05, -h * 0.5 - 0.05, w * 0.5 + 0.05, -h * 0.5], [-w * 0.5 - 0.05, h * 0.5, w * 0.5 + 0.05, h * 0.5 + 0.05],
			[-w * 0.5 - 0.05, -h * 0.5, -w * 0.5, h * 0.5], [w * 0.5, -h * 0.5, w * 0.5 + 0.05, h * 0.5], [-0.015, -h * 0.5, 0.015, h * 0.5], [-w * 0.5, -0.015, w * 0.5, 0.015]]:
		View3D.box(group, Vector3(fx0, at.y + r[1], at.z + r[0]), Vector3(fx1, at.y + r[3], at.z + r[2]), frame)
