class_name Monster3D
extends Node3D
## A monster in the diorama. The body is a toy-like nightmare built from
## primitives per monster (Shadow: tall, thin, too-long arms; Fiddler: hunched,
## red coat, fiddle; Mistress: pale, veiled, a long dress). Its glowing eyes
## ignore depth, so in a dark room only the eyes show through the veil. Asleep,
## the first monster's eyes blink from the attic. Its trick shows: notes while
## a tune plays, a lean and streaks on a dash, dead still while watched.

var monster: MonsterSim
var sleep_point: Vector3 = Vector3.INF

var _body: Node3D
var _eyes: Node3D
var _eye_mats: Array[StandardMaterial3D] = []
var _notes: Label3D
var _alpha: float = 0.0
var _t: float = 0.0
var _lane_z: float = INF
## Set by House: the cutaway fades views in rows in front of the camera's.
var diorama: Diorama
var _parts: Array[GeometryInstance3D] = []
var _halo: OmniLight3D
## Body meshes with the outline in the glow colour, and whether it is on.
var _outlined: Array[MeshInstance3D] = []
var _outline_on: bool = false


func setup(p_monster: MonsterSim, p_sleep: Vector3) -> void:
	monster = p_monster
	sleep_point = p_sleep
	_body = Node3D.new()
	add_child(_body)
	match monster.data.id:
		&"fiddler":
			_fiddler()
		&"mistress":
			_mistress()
		_:
			_shadow()
	for g: Node in _body.find_children("*", "GeometryInstance3D", true, false):
		_parts.append(g)
	_eyes = Node3D.new()
	add_child(_eyes)
	for side: float in [-1.0, 1.0]:
		var e := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.032
		s.height = 0.064
		e.mesh = s
		var m := View3D.glow(monster.data.glow_color, 4.0)
		m.no_depth_test = true
		m.render_priority = 2
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		e.material_override = m
		e.position = Vector3(side * 0.06, 0, 0)
		_eyes.add_child(e)
		_eye_mats.append(m)
	_notes = Label3D.new()
	_notes.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_notes.pixel_size = 0.005
	_notes.font_size = 40
	_notes.modulate = monster.data.glow_color
	_notes.no_depth_test = true
	_notes.outline_size = 6
	add_child(_notes)
	# A faint halo in the monster's colour: who is near shows on the walls.
	_halo = OmniLight3D.new()
	_halo.light_color = monster.data.glow_color
	_halo.omni_range = 1.4
	_halo.omni_attenuation = 2.0
	_halo.light_energy = 0.0
	_halo.position = Vector3(0, 0.8, 0.25)
	add_child(_halo)


func _process(delta: float) -> void:
	if monster == null:
		return
	_t += delta
	var b: MoverState = monster.body
	_alpha = minf(1.0, _alpha + delta * 1.2) if monster.active else maxf(0.0, _alpha - delta * 2.0)
	var target_z: float = View3D.lane_z(b.lane) - 0.05
	_lane_z = target_z if _lane_z == INF else lerpf(_lane_z, target_z, minf(1.0, delta * 5.0))
	var p: Vector3 = View3D.world(b.pos, b.lane)
	position = Vector3(p.x, p.y, _lane_z)
	_body.visible = _alpha > 0.01
	_halo.light_energy = _alpha * (0.5 + 0.15 * sin(_t * 2.3))
	_halo.visible = _alpha > 0.01
	var cut: float = diorama.cut_fade(b.lane) if diorama != null else 0.0
	for g: GeometryInstance3D in _parts:
		g.transparency = maxf(1.0 - _alpha, cut)
	var want_outline: bool = _alpha > 0.9 and cut < 0.05
	if want_outline != _outline_on:
		_outline_on = want_outline
		if _outlined.is_empty():
			_outlined = View3D.outline_targets(_body, 0.05, true)
		View3D.set_outline(_outlined, View3D.outline(monster.data.glow_color, 0.012, 1.6) if want_outline else null)
	var still: bool = monster.seen
	var sway: float = 0.0 if still else sin(_t * 3.0) * 0.06
	_body.rotation_degrees.y = 55.0 * float(b.face)
	_body.rotation.z = sway - (0.35 * float(b.face) if monster.mood == MonsterSim.Mood.DASH else 0.0)
	# Eyes: on the face while awake; blinking in the attic while asleep.
	var head: Vector3 = Vector3(0.05 * float(b.face), _eye_height(), 0.12)
	if monster.active or sleep_point == Vector3.INF:
		_eyes.position = head
		_set_eyes(_alpha * (0.8 + 0.2 * sin(_t * 5.0)))
	else:
		_eyes.global_position = sleep_point
		_set_eyes(0.1 if sin(_t * 0.7) > 0.93 else 0.9)
	# Trick marks.
	match monster.mood:
		MonsterSim.Mood.TUNE:
			_notes.text = "♪ ♫" if fmod(_t, 0.8) < 0.4 else "♫ ♪"
			_notes.position = Vector3(0.2, _eye_height() + 0.35 + sin(_t * 3.0) * 0.05, 0)
		MonsterSim.Mood.DASH:
			_notes.text = "≡"
			_notes.position = Vector3(-0.35 * float(b.face), _eye_height() * 0.6, 0)
		_:
			_notes.text = ""


func _set_eyes(a: float) -> void:
	for m: StandardMaterial3D in _eye_mats:
		m.albedo_color.a = clampf(a, 0.0, 1.0)
		m.emission_energy_multiplier = 4.0 * clampf(a, 0.0, 1.0)


func _eye_height() -> float:
	match monster.data.id:
		&"fiddler":
			return 0.8
		&"mistress":
			return 1.05
	return 1.12


func _shadow() -> void:
	var c := _dark(monster.data.color)
	_part(Character3D._capsule(0.1, 0.9), Vector3(0, 0.55, 0), c).scale = Vector3(1.0, 1.0, 0.7)
	_part(Character3D._sphere(0.11), Vector3(0.03, 1.1, 0.02), c).scale = Vector3(0.9, 1.2, 0.9)
	for side: float in [-1.0, 1.0]:
		var arm := _part(Character3D._capsule(0.03, 0.8), Vector3(side * 0.13, 0.55, 0.05), c)
		arm.rotation.z = side * 0.18
		_part(Character3D._capsule(0.025, 0.12), Vector3(side * 0.2, 0.14, 0.08), c).rotation.x = 0.6
	# Wisps at the feet.
	_part(Character3D._cone(0.1, 0.18, 0.2), Vector3(0, 0.08, 0), c)


func _fiddler() -> void:
	var coat := _dark(monster.data.color)
	var skin := _dark(Color(0.55, 0.6, 0.5))
	_part(Character3D._cone(0.12, 0.2, 0.55), Vector3(0, 0.3, 0), coat)
	_part(Character3D._sphere(0.13), Vector3(0.06, 0.75, 0.04), skin)
	_part(Character3D._cone(0.0, 0.12, 0.18), Vector3(0.06, 0.93, 0.04), _dark(Color(0.1, 0.08, 0.08)))
	# The fiddle under the chin and the bow.
	var fiddle := _part(Character3D._box(Vector3(0.28, 0.1, 0.04)), Vector3(0.18, 0.62, 0.14), _dark(Color(0.55, 0.3, 0.12)))
	fiddle.rotation.z = 0.4
	var bow := _part(Character3D._box(Vector3(0.36, 0.012, 0.012)), Vector3(0.12, 0.55, 0.2), _dark(Color(0.8, 0.75, 0.6)))
	bow.rotation.z = -0.5


func _mistress() -> void:
	var dress := _dark(monster.data.color)
	_part(Character3D._cone(0.08, 0.3, 0.9), Vector3(0, 0.45, 0), dress)
	_part(Character3D._capsule(0.08, 0.3), Vector3(0, 0.88, 0), dress)
	_part(Character3D._sphere(0.1), Vector3(0, 1.06, 0.02), _dark(Color(0.92, 0.9, 0.95)))
	var veil := _part(Character3D._cone(0.05, 0.16, 0.34), Vector3(0, 1.02, -0.02), View3D.mat(Color(0.95, 0.95, 1.0, 0.45), 0.3))
	veil.rotation.x = -0.15
	for side: float in [-1.0, 1.0]:
		_part(Character3D._capsule(0.03, 0.4), Vector3(side * 0.12, 0.72, 0.06), dress).rotation.x = -0.9


## Monster materials glow faintly from within: seen in light, strange in dark.
func _dark(c: Color) -> StandardMaterial3D:
	var m := View3D.mat(c, 0.6)
	m.rim_enabled = true
	m.rim = 0.6
	m.rim_tint = 0.2
	m.emission_enabled = true
	m.emission = c.lightened(0.2)
	m.emission_energy_multiplier = 0.15
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	View3D.toon(m)
	return m


func _part(mesh: Mesh, at: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.material_override = m
	_body.add_child(mi)
	return mi
