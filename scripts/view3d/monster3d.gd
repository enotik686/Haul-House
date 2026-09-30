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
## Mimic: the furniture it poses as while asleep (breathes, blinks now and then).
var _disguise: Node3D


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
		&"mimic":
			_mimic()
		&"maid":
			_maid()
		&"ghost_child":
			_ghost_child()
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
	# Inside the walls (an ambush) it is gone from sight, eyes and all.
	var shown: bool = monster.active and monster.mood != MonsterSim.Mood.LURK
	_alpha = minf(1.0, _alpha + delta * 1.2) if shown else maxf(0.0, _alpha - delta * 2.0)
	var target_z: float = (diorama.walk_z(b.pos, b.lane) if diorama != null else View3D.lane_z(b.lane)) - 0.05
	_lane_z = target_z if _lane_z == INF else lerpf(_lane_z, target_z, minf(1.0, delta * 5.0))
	var p: Vector3 = View3D.world(b.pos, b.lane)
	position = Vector3(p.x, p.y, _lane_z)
	_body.visible = _alpha > 0.01
	_footprints(delta, shown)
	_halo.light_energy = _alpha * (0.5 + 0.15 * sin(_t * 2.3))
	_halo.visible = _alpha > 0.01
	var cut: float = diorama.cut_fade(b.lane) if diorama != null else 0.0
	var fade: float = maxf(1.0 - _alpha, cut)
	# Snap to opaque: a half-transparent body under an outline hull turns into
	# a solid blob of the hull colour.
	if fade < 0.03:
		fade = 0.0
	for g: GeometryInstance3D in _parts:
		g.transparency = fade
	var want_outline: bool = fade <= 0.0
	if want_outline != _outline_on:
		_outline_on = want_outline
		if _outlined.is_empty():
			_outlined = View3D.outline_targets(_body, 0.05, true)
		View3D.set_outline(_outlined, View3D.outline(monster.data.glow_color, View3D.INK_WIDTH, 1.6) if want_outline else null)
	if _disguise != null:
		_disguise.visible = monster.disguised and not monster.active
		_disguise.scale = Vector3(1.0, 1.0 + 0.025 * sin(_t * 1.3), 1.0)
		if _disguise.visible:
			for g: Node in _disguise.find_children("*", "GeometryInstance3D", true, false):
				(g as GeometryInstance3D).transparency = cut
	var still: bool = monster.seen
	var sway: float = 0.0 if still else sin(_t * 3.0) * 0.06
	_body.rotation_degrees.y = 55.0 * float(b.face)
	_body.rotation.z = sway - (0.35 * float(b.face) if monster.mood == MonsterSim.Mood.DASH else 0.0)
	# Eyes: on the face while awake; blinking in the attic while asleep.
	var head: Vector3 = Vector3(0.05 * float(b.face), _eye_height(), 0.12)
	if _disguise != null and _disguise.visible:
		# The tell: the "furniture" blinks once every few seconds.
		_eyes.position = Vector3(0.0, 0.42, 0.25)
		_set_eyes(1.0 if fmod(_t, 7.0) < 0.18 else 0.0)
	elif shown or sleep_point == Vector3.INF:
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
	# The hunt reads at a glance: "!" while it has someone, "?" while it
	# searches where it lost them.
	if monster.active and monster.mood != MonsterSim.Mood.TUNE:
		if monster.hunt_target >= 0:
			_notes.text = "!"
			_notes.modulate = View3D.DANGER
			_notes.position = Vector3(0.0, _eye_height() + 0.3 + absf(sin(_t * 6.0)) * 0.05, 0)
		elif monster.mood == MonsterSim.Mood.SEARCH:
			_notes.text = "?"
			_notes.modulate = monster.data.glow_color
			_notes.position = Vector3(0.0, _eye_height() + 0.3, 0)
		else:
			_notes.modulate = monster.data.glow_color


func _set_eyes(a: float) -> void:
	for m: StandardMaterial3D in _eye_mats:
		m.albedo_color.a = clampf(a, 0.0, 1.0)
		m.emission_energy_multiplier = 4.0 * clampf(a, 0.0, 1.0)


func _eye_height() -> float:
	match monster.data.id:
		&"mimic":
			return 0.5
		&"maid":
			return 0.98
		&"ghost_child":
			return 0.62
		&"fiddler":
			return 0.8
		&"mistress":
			return 1.05
	return 1.12


## A cabinet with a mouth: the disguise model, and awake the same with teeth.
func _mimic() -> void:
	var path: String = "res://assets/models/furniture/%s.glb" % monster.data.disguise_model
	if ResourceLoader.exists(path):
		_disguise = (load(path) as PackedScene).instantiate()
		_disguise.position = Vector3(-0.3, 0.0, 0.3)
		add_child(_disguise)
		View3D.set_outline(View3D.outline_targets(_disguise, 0.03), View3D.outline(View3D.LOOT, 0.014, 1.4))
		var awake: Node3D = (load(path) as PackedScene).instantiate()
		awake.position = Vector3(-0.3, 0.0, 0.3)
		_body.add_child(awake)
	var mouth := _part(Character3D._box(Vector3(0.5, 0.12, 0.05)), Vector3(0.0, 0.3, 0.32), _dark(Color(0.5, 0.05, 0.08)))
	mouth.name = "Mouth"
	for k: int in 6:
		_part(Character3D._box(Vector3(0.04, 0.06, 0.02)), Vector3(-0.2 + k * 0.08, 0.35, 0.35), _dark(Color(0.95, 0.93, 0.85)))


## A maid: long dark dress, white apron and cap, a feather duster.
func _maid() -> void:
	var dress := _dark(monster.data.color)
	var white := _dark(Color(0.95, 0.94, 0.92))
	_part(Character3D._cone(0.1, 0.28, 0.75), Vector3(0, 0.38, 0), dress)
	_part(Character3D._box(Vector3(0.24, 0.5, 0.02)), Vector3(0, 0.4, 0.16), white)
	_part(Character3D._capsule(0.09, 0.28), Vector3(0, 0.8, 0), dress)
	_part(Character3D._sphere(0.1), Vector3(0, 0.98, 0.02), _dark(Color(0.85, 0.82, 0.86)))
	_part(Character3D._box(Vector3(0.18, 0.04, 0.12)), Vector3(0, 1.08, 0.0), white)
	var duster := _part(Character3D._capsule(0.012, 0.4), Vector3(0.22, 0.75, 0.08), _dark(Color(0.4, 0.28, 0.18)))
	duster.rotation.z = -0.6
	_part(Character3D._sphere(0.07), Vector3(0.36, 0.93, 0.08), _dark(Color(0.9, 0.55, 0.7)))


## A child under a sheet: small, see-through, two dark eye holes.
func _ghost_child() -> void:
	var sheet := _dark(Color(monster.data.color, 0.7))
	_part(Character3D._cone(0.05, 0.22, 0.6), Vector3(0, 0.3, 0), sheet)
	_part(Character3D._sphere(0.13), Vector3(0, 0.62, 0), sheet)
	for side: float in [-1.0, 1.0]:
		_part(Character3D._sphere(0.025), Vector3(side * 0.05, 0.64, 0.12), _dark(Color(0.05, 0.05, 0.08)))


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


## Glowing footprints in its colour where it walked, fading over FOOT_LIFE
## seconds: the crew can read where it went (and see it was here).
const FOOT_EVERY: float = 0.45
const FOOT_LIFE: float = 8.0
var _foot_t: float = 0.0
var _foot_side: float = 1.0
var _last_foot_x: float = INF

func _footprints(delta: float, shown: bool) -> void:
	_foot_t -= delta
	if not shown or not monster.body.grounded or _foot_t > 0.0:
		return
	var b: MoverState = monster.body
	if absf(b.pos.x - _last_foot_x) < 12.0:
		return
	_foot_t = FOOT_EVERY
	_last_foot_x = b.pos.x
	_foot_side = -_foot_side
	var mat := View3D.glow(Color(monster.data.glow_color, 0.7), 1.5)
	mat.no_depth_test = false
	var print_mesh := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.11)
	print_mesh.mesh = q
	print_mesh.material_override = mat
	print_mesh.rotation_degrees.x = -90.0
	var parent: Node = get_parent()
	if parent == null:
		return
	parent.add_child(print_mesh)
	print_mesh.global_position = global_position + Vector3(0.0, 0.006, 0.05 * _foot_side)
	var tw: Tween = print_mesh.create_tween()
	tw.tween_property(mat, ^"albedo_color:a", 0.0, FOOT_LIFE)
	tw.parallel().tween_property(mat, ^"emission_energy_multiplier", 0.0, FOOT_LIFE)
	tw.tween_callback(print_mesh.queue_free)


var _whisper: Label3D

## A muttered line by the monster, like a whisper (fades out).
func mutter(text: String) -> void:
	if _whisper == null:
		_whisper = Label3D.new()
		_whisper.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_whisper.pixel_size = 0.0026
		_whisper.font_size = 30
		_whisper.outline_size = 10
		_whisper.outline_modulate = Color(0.0, 0.0, 0.02, 0.9)
		_whisper.no_depth_test = true
		_whisper.render_priority = 4
		add_child(_whisper)
	_whisper.text = text
	_whisper.modulate = Color(monster.data.glow_color.lightened(0.3), 1.0)
	_whisper.position = Vector3(0.0, _eye_height() + 0.45, 0.2)
	var tw: Tween = _whisper.create_tween()
	tw.tween_interval(2.0)
	tw.tween_property(_whisper, ^"modulate:a", 0.0, 0.8)
