class_name Character3D
extends Node3D
## A mover as a chunky cartoon figure: a KayKit character (CC0, PeopleModel;
## the outfit's "look" picks which one) with the shirt and trousers
## in the outfit colours, hats and glasses on the head bone and hood / tie /
## skirt on the chest bone. Follows a
## MoverState: idle, walk, sprint, jump, fall, carry (arms from the kit's
## holding pose over the walk), stun; landing squash. Name, stamina, talk
## marks and speech bubbles float above. No gameplay logic here.

## Turn towards the walking direction, but keep the face a bit to the camera.
const FACE_ANGLE: float = 36.0
## How fast a figure turns to where it walks (degrees per second).
const TURN_SPEED: float = 900.0
## Forward lean (radians) at a run.
const LEAN: float = 0.07
const DEFAULT_LOOK: String = "male-a"
## Ground speed (m/s) at which walk and sprint play at normal speed, and the
## speed from which the figure sprints.
const WALK_REF: float = 0.6
const SPRINT_REF: float = 1.5
const SPRINT_FROM: float = 1.0
## The skull of every figure (rest pose, model units): the outfit pieces were
## designed around a head sphere of radius 0.145 centred 0.13 above the neck
## pivot, and around a torso centred 0.15 above the hips with half size
## (0.13, 0.17, 0.104); "head space" and "torso space" map those onto the kit.
const HEAD_CENTER := Vector3(0.0, 0.507, -0.002)
const HEAD_HALF := Vector3(0.21, 0.164, 0.17)
const OLD_HEAD_CENTER := Vector3(0.0, 0.13, 0.0)
const OLD_HEAD_R: float = 0.145
const TORSO_CENTER := Vector3(0.0, 0.26, -0.029)
const TORSO_HALF := Vector3(0.15, 0.084, 0.12)
const OLD_TORSO_CENTER := Vector3(0.0, 0.15, 0.0)
const OLD_TORSO_HALF := Vector3(0.13, 0.17, 0.104)
## Eye height in head space (glasses).
const EYE_Y: float = 0.11
## Loops in the kit are exported without a loop flag.
const LOOPED: PackedStringArray = ["idle", "walk", "sprint", "fall", "holding-both", "attack-kick-right"]
## Top styles the shader draws (others are plain + pieces on the torso).
const TOP_STYLES: Dictionary[StringName, int] = {&"stripes": 1, &"overalls": 2, &"vest": 3}
const BOTTOM_STYLES: Dictionary[StringName, int] = {&"plaid": 1, &"track": 2, &"cargo": 3}
## Emotes (MoverState.emote indexes this): the kit animation, the bubble and
## how long it shows. Russian message ids.
const EMOTES: Array[Dictionary] = [
	{"anim": &"interact-right", "text": "Тсс!", "time": 2.0},
	{"anim": &"holding-right-shoot", "text": "Туда →", "time": 2.0},
	{"anim": &"interact-left", "text": "Привет!", "time": 1.8},
	{"anim": &"emote-yes", "text": "Сюда!", "time": 2.0},
	{"anim": &"die", "text": "…", "time": 3.0},
	{"anim": &"attack-kick-right", "text": "♪", "time": 3.0},
	# MoverState.BOOST_EMOTE: hands cupped, a mate jumping off them goes higher.
	{"anim": &"boost", "text": "🤲 Подсажу!", "time": 3.0},
]
## Their names in the emote wheel.
const EMOTE_NAMES: PackedStringArray = ["Тсс!", "Указать", "Помахать", "Сюда!", "Обморок", "Танец", "Подсадить"]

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
## Set by House: the cutaway fades views in rows in front of the camera's.
var diorama: Diorama
## An animation to hold instead of the state machine (photo poses, emotes);
## empty = follow the mover.
var forced_anim: StringName = &""
## Lines when fear gets bad (Russian message ids), and their cooldown.
const SCARED: PackedStringArray = ["Мамочки…", "Оно рядом!", "Не дыши…", "Я тут не работаю!", "Кто выключил смелость?!"]
var _scared_cd: float = 0.0
## View-only step towards the camera when another figure stands on the same
## spot (House sets it), so two movers never melt into one.
var nudge_z: float = 0.0
## A short line over the head (mishaps: "Ай, мизинчик!"), shown for quip_time.
var quip: String = ""
var quip_time: float = 0.0

var _body: Node3D
var _model: Node3D
var _look: String = ""
var _skel: Skeleton3D
var _anim: AnimationPlayer
## The model's recolourable materials (PeopleModel.dress_parts).
var _parts: Dictionary = {}
var _head_space: Node3D
var _torso_space: Node3D
var _arm_bones: PackedInt32Array = PackedInt32Array()
var _torso_bone: int = -1
var _hold_pose: Array[Quaternion] = []
## Bone -> pose scale for the caricature proportions (CharacterModel.CARICATURE).
var _caricature: Dictionary = {}
var _carry: float = 0.0
var _name_label: Label3D
var _pace_label: Label3D
var _bubble_label: Label3D
var _turn: float = FACE_ANGLE
var _lean: float = 0.0
var _prev_depth: float = INF
## Walking deeper / out of the room (m/s, + = away from the camera), eased.
var _depth_speed: float = 0.0
var _was_grounded: bool = true
var _squash: float = 0.0
var _t: float = 0.0
## The clip last started (see the one-shot hold in _process).
var _last_anim: StringName = &""
var _lane_z: float = INF
var _geo: Array[GeometryInstance3D] = []
var _faded: float = -1.0
var _torch: SpotLight3D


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


func _build() -> void:
	_body = Node3D.new()
	add_child(_body)
	# A small crew-coloured footprint stays legible when two movers overlap.
	# It also marks the real floor contact point in the 3/4 camera.
	var marker := MeshInstance3D.new()
	marker.mesh = _torus(0.23, 0.29)
	var marker_mat := StandardMaterial3D.new()
	marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker_mat.albedo_color = Color(color, 0.75)
	marker_mat.emission_enabled = true
	marker_mat.emission = color
	marker_mat.emission_energy_multiplier = 0.3
	marker.material_override = marker_mat
	marker.position.y = 0.025
	add_child(marker)
	# Floating labels.
	_name_label = _label(0.0024, 26)
	_name_label.position = Vector3(0, 1.04, 0)
	_name_label.text = display_name
	_pace_label = _label(0.0022, 24)
	_pace_label.position = Vector3(0, 0.95, 0)
	_pace_label.modulate = Color(1.0, 0.72, 0.28)
	_bubble_label = _label(0.003, 30)
	_bubble_label.position = Vector3(0, 1.18, 0)
	# Flashlight (a tool with light_radius_mul > 1): a beam in the walking
	# direction, visible in the volumetric haze.
	_torch = SpotLight3D.new()
	_torch.light_color = Color(1.0, 0.93, 0.78)
	_torch.spot_range = 3.2
	_torch.spot_angle = 22.0
	_torch.spot_attenuation = 0.8
	_torch.light_volumetric_fog_energy = 2.5
	_torch.shadow_enabled = SettingsManager.quality == "high"
	_torch.position = Vector3(0, 0.5, 0.12)
	_torch.visible = false
	add_child(_torch)


## Loads the figure for a look ("male-a" ... "female-f" -> PeopleModel.LOOKS:
## a KayKit character, CC0): own per-surface materials
## (toon; the shirt and trousers take the outfit colours in _dress), the
## animation player driven by hand with the kit's clips under the names this
## script uses, a computed carry pose, and the head / torso spaces for hats,
## glasses and pieces.
func _load_look(look: String) -> void:
	if not PeopleModel.LOOKS.has(look):
		look = DEFAULT_LOOK
	if look == _look:
		return
	_look = look
	if _model != null:
		_model.queue_free()
	_model = PeopleModel.instantiate(look)
	_model.scale = Vector3.ONE * PeopleModel.scale_for(_model)
	_body.add_child(_model)
	_parts = PeopleModel.dress_parts(_model)
	_skel = _model.find_children("*", "Skeleton3D", true, false)[0]
	_anim = _model.find_children("*", "AnimationPlayer", true, false)[0]
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	PeopleModel.alias_animations(_anim)
	_anim.play(&"idle")
	_arm_bones = PackedInt32Array([_skel.find_bone(PeopleModel.UPPER_ARMS[0]), _skel.find_bone(PeopleModel.UPPER_ARMS[1])])
	_torso_bone = _skel.find_bone(PeopleModel.TORSO)
	_hold_pose = PeopleModel.hold_pose(_skel)
	_caricature = CharacterModel.caricature_pose(_skel, PeopleModel.CARICATURE)
	# Outfit spaces on the bones: the pieces were designed around a head
	# sphere and a torso box (OLD_*), mapped onto this model's head and chest.
	var spaces: Dictionary = PeopleModel.spaces(_model, _skel, OLD_HEAD_CENTER, OLD_HEAD_R, OLD_TORSO_CENTER, OLD_TORSO_HALF)
	var head := BoneAttachment3D.new()
	head.bone_name = PeopleModel.HEAD
	_skel.add_child(head)
	_head_space = Node3D.new()
	_head_space.transform = spaces["head"]
	head.add_child(_head_space)
	var torso := BoneAttachment3D.new()
	torso.bone_name = PeopleModel.TORSO
	_skel.add_child(torso)
	_torso_space = Node3D.new()
	_torso_space.transform = spaces["torso"]
	torso.add_child(_torso_space)


## The rotations one animation holds for the given bones (at its start).
func _pose_of(anim_name: StringName, bones: PackedInt32Array) -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	var anim: Animation = _anim.get_animation(anim_name) if _anim.has_animation(anim_name) else null
	for b: int in bones:
		var q: Quaternion = _skel.get_bone_rest(b).basis.get_rotation_quaternion()
		if anim != null:
			for t: int in anim.get_track_count():
				if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D \
						and String(anim.track_get_path(t)).ends_with(":" + _skel.get_bone_name(b)):
					q = anim.rotation_track_interpolate(t, 0.0)
		out.append(q)
	return out


func _process(delta: float) -> void:
	if mover == null or _anim == null:
		return
	_t += delta
	quip_time = maxf(0.0, quip_time - delta)
	visible = mover.present and not mover.hidden
	var target_z: float = diorama.walk_z(mover.pos, mover.lane, mover.depth, int(mover.on_stairs)) if diorama != null else View3D.lane_z(mover.lane)
	_lane_z = target_z if _lane_z == INF else lerpf(_lane_z, target_z, minf(1.0, delta * 6.0))
	var p: Vector3 = View3D.world(mover.pos, mover.lane)
	position = Vector3(p.x, p.y, _lane_z + nudge_z)
	# Carried out cold: lies over the carrier's shoulders.
	if mover.down and mover.dragged_by >= 0:
		position += Vector3(0.0, 0.5, 0.06)
	# Fear: the figure says so once when it gets bad (no body shake: a fast
	# tremble read as a glitch on screen).
	if mover.fear > 0.75 and _scared_cd <= 0.0 and quip_time <= 0.0:
		_scared_cd = 9.0
		say(tr(SCARED[randi() % SCARED.size()]), 1.4)
	_scared_cd = maxf(0.0, _scared_cd - delta)
	_apply_fade(mover.lane)
	# Speed in the floor plane: along the row and into the room (W / S).
	if _prev_depth == INF or mover.on_stairs:
		_prev_depth = mover.depth
	# The sim steps at 60 Hz, frames come faster: take its own speed for a
	# local mover; a remote one (depth from the network) is estimated, smoothed.
	if mover.simulated:
		_depth_speed = mover.vdepth * HouseLayout.DEPTH_UNIT_M
	else:
		var dz: float = (mover.depth - _prev_depth) * HouseLayout.DEPTH_UNIT_M / maxf(delta, 0.0001)
		_depth_speed = lerpf(_depth_speed, clampf(dz, -6.0, 6.0), minf(1.0, delta * 6.0))
	_prev_depth = mover.depth
	var vx: float = View3D.m(mover.vel.x)
	var speed: float = Vector2(vx, _depth_speed).length()
	# Facing: the way you walk, like any 3D figure (W = back to the camera,
	# S = face to it, D = side on), turning at TURN_SPEED; standing still keeps
	# the last facing. Carrying a long thing both carriers face along the row.
	var deep: float = 0.0 if mover.item != null and mover.item.data.grips == 2 else _depth_speed
	var planar := Vector2(vx, deep)
	if planar.length() > 0.08:
		var want: float = atan2(vx, -deep)
		_turn = rad_to_deg(rotate_toward(deg_to_rad(_turn), want, deg_to_rad(TURN_SPEED) * delta))
	# A little lean into the run.
	_lean = lerpf(_lean, clampf(planar.length() / SPRINT_REF, 0.0, 1.4) * LEAN, minf(1.0, delta * 8.0))
	_body.rotation = Vector3(_lean, deg_to_rad(_turn), 0.0)
	# Landing squash.
	if mover.grounded and not _was_grounded:
		_squash = 1.0
	_was_grounded = mover.grounded
	_squash = maxf(0.0, _squash - delta * 5.0)
	var sq: float = _squash * 0.18
	_body.scale = Vector3(1.0 + sq * 0.6, 1.0 - sq, 1.0 + sq * 0.6)
	# Animation by state.
	var anim: StringName = &"idle"
	var rate: float = 1.0
	if not forced_anim.is_empty():
		anim = forced_anim
	elif mover.emote >= 0 and mover.emote < EMOTES.size() and mover.item == null and mover.stun <= 0.0 and not mover.down and speed < 0.3:
		anim = EMOTES[mover.emote]["anim"]
	elif mover.down:
		# Out cold (dragged or lying): flat on the floor.
		anim = &"die"
	elif mover.stun > 0.0:
		# A stubbed toe hops, an exhausted mover sits down, the rest falls flat.
		anim = &"stub" if mover.mishap == &"stub" else (&"exhausted" if mover.mishap == &"exhausted" else &"die")
	elif not mover.grounded:
		anim = &"jump" if mover.vel.y < 0.0 else &"fall"
	elif speed > 0.05:
		anim = &"sprint" if speed > SPRINT_FROM else &"walk"
		rate = clampf(speed / (SPRINT_REF if anim == &"sprint" else WALK_REF), 0.5, 2.2)
	# A one-shot clip (falling down, sitting down) that has played out holds
	# its last pose instead of starting over.
	var held: bool = anim == _last_anim and not _anim.is_playing()
	if _anim.current_animation != anim and _anim.has_animation(anim) and not held:
		_anim.play(anim, 0.12)
		_last_anim = anim
	var before: float = _anim.current_animation_position
	_anim.speed_scale = rate
	_anim.advance(delta)
	for b: int in _caricature:
		_skel.set_bone_pose_scale(b, _caricature[b])
	_footsteps(anim, before, speed)
	# Carrying: the arms hold the kit's carry pose over whatever the legs do;
	# a heavy load bends the back a little.
	var carrying: bool = (mover.item != null or mover.dragging >= 0) and mover.stun <= 0.0
	_carry = move_toward(_carry, 1.0 if carrying else 0.0, delta * 6.0)
	if _carry > 0.0:
		for i: int in _arm_bones.size():
			var b: int = _arm_bones[i]
			_skel.set_bone_pose_rotation(b, _skel.get_bone_pose_rotation(b).slerp(_hold_pose[i], _carry))
		if carrying and _torso_bone >= 0:
			var lean: float = (1.0 - mover.speed_mul) * 0.35 * _carry
			_skel.set_bone_pose_rotation(_torso_bone, _skel.get_bone_pose_rotation(_torso_bone) * Quaternion(Vector3.RIGHT, lean))
	_flail()
	_update_torch(delta)
	_update_labels()


## A step sound each time a foot lands (twice per walk / sprint cycle):
## quiet at a slow pace, heavier under a load, grass in the yard.
func _footsteps(anim: StringName, before: float, speed: float) -> void:
	if (anim != &"walk" and anim != &"sprint") or not mover.grounded or speed < 0.1:
		return
	var length: float = _anim.current_animation_length
	if length <= 0.0:
		return
	var now: float = _anim.current_animation_position
	var half: float = length * 0.5
	if floori(before / half) != floori(now / half) or now < before:
		var loud: float = -4.0 * (1.0 - mover.pace) + (4.0 if mover.item != null else 0.0)
		var outside: bool = mover.lane == 0 and diorama != null and diorama.layout.room_at(mover.pos, 0) < 0
		Sfx.play(self, &"step_grass" if outside else &"step", Vector3.ZERO, loud)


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
	# Stamina while carrying: it runs out -> the item slips out of the hands.
	# (The pace shows only in each player's own HUD, not over the heads.)
	if mover.down:
		pips = "✚"
	elif mover.item != null and mover.stamina < 0.98:
		var s: int = ceili(mover.stamina * 5.0)
		pips = "⚡" + "■".repeat(s) + "□".repeat(5 - s)
	# Health while it is not full (it comes back very slowly): hearts over the head.
	var max_hp: float = GameManager.balance.max_hp
	if not mover.down and mover.hp < max_hp - 0.5:
		var h: int = clampi(ceili(mover.hp / max_hp * 5.0), 0, 5)
		pips = "♥" + "■".repeat(h) + "□".repeat(5 - h) + ("\n" + pips if not pips.is_empty() else "")
	_pace_label.text = pips
	var hurt_low: bool = not mover.down and mover.hp < GameManager.balance.max_hp * 0.34
	_pace_label.modulate = Color(1.0, 0.35, 0.3) if hurt_low or (mover.item != null and mover.stamina < 0.3) else Color(1.0, 0.72, 0.28)
	if quip_time > 0.0:
		_bubble_label.text = quip
	elif not bubble.is_empty():
		_bubble_label.text = bubble
	elif mover.emote >= 0 and mover.emote < EMOTES.size():
		_bubble_label.text = tr(EMOTES[mover.emote]["text"])
	elif talking > 0.05:
		_bubble_label.text = ")))" if talking > 0.5 else "))"
	else:
		_bubble_label.text = ""



## Says a line over the head for a while (translated by the caller).
func say(text: String, time: float = 1.6) -> void:
	quip = text
	quip_time = time


## A comic fall: while tumbling, arms and legs flail (decaying) over the fall
## animation, like a rag doll.
func _flail() -> void:
	if mover.tumble <= 0.0 or _skel == null:
		return
	var k: float = clampf(mover.tumble, 0.0, 1.0)
	var bones: PackedStringArray = PeopleModel.UPPER_ARMS + PeopleModel.UPPER_LEGS
	for i: int in bones.size():
		var b: int = _skel.find_bone(bones[i])
		if b < 0:
			continue
		var wob := Quaternion(Vector3(1.0, 0.3 * (i % 2), 0.2).normalized(), sin(_t * (13.0 + i * 3.0) + i) * 0.9 * k)
		_skel.set_bone_pose_rotation(b, _skel.get_bone_pose_rotation(b) * wob)

# --- outfit ------------------------------------------------------------------


## Applies the outfit: the look (which figure), the shader's colours and
## patterns, and the pieces on the head and torso.
func _dress() -> void:
	var look: CosmeticData = pieces.get(&"look")
	_load_look(String(look.style) if look != null else DEFAULT_LOOK)
	if look != null:
		PeopleModel.tint_head(_parts, look.color, look.color2)
	if _parts.is_empty():
		return
	_geo.clear()
	_faded = -1.0
	for space: Node3D in [_head_space, _torso_space]:
		for c: Node in space.get_children():
			c.queue_free()
	var top: CosmeticData = pieces.get(&"top")
	var bottom: CosmeticData = pieces.get(&"bottom")
	var hat: CosmeticData = pieces.get(&"hat")
	var glasses: CosmeticData = pieces.get(&"glasses")
	var top_col: Color = _cloth(top)
	var top_style: StringName = top.style if top != null else &"tee"
	var bot_style: StringName = bottom.style if bottom != null else &"jeans"
	# The shirt takes the top colours, the trousers the bottom's; faces, hair,
	# skin and shoes stay the model's own.
	PeopleModel.recolor(_parts, top_col, top.color2 if top != null else top_col.darkened(0.3),
			_cloth(bottom) if bottom != null else Color(0.2, 0.3, 0.55), bottom.color2 if bottom != null else Color(0.1, 0.1, 0.12))
	match top_style:
		&"hoodie":
			_cloth_mesh(_torso_space, _sphere(0.11), Vector3(0, 0.33, -0.08), top_col.darkened(0.15)).scale = Vector3(1.2, 0.8, 0.8)
			_cloth_mesh(_torso_space, _box(Vector3(0.16, 0.06, 0.02)), Vector3(0, 0.08, 0.11), top_col.darkened(0.12))
		&"suit":
			_cloth_mesh(_torso_space, _box(Vector3(0.07, 0.16, 0.02)), Vector3(0, 0.2, 0.105), top.color2)
			_cloth_mesh(_torso_space, _box(Vector3(0.022, 0.12, 0.01)), Vector3(0, 0.18, 0.118), Color(0.75, 0.15, 0.2))
		&"bowling":
			# A 1950s bowling shirt: a contrast panel down the front and a collar.
			_cloth_mesh(_torso_space, _box(Vector3(0.09, 0.26, 0.02)), Vector3(0.05, 0.14, 0.105), top.color2)
			for side: float in [-1.0, 1.0]:
				_cloth_mesh(_torso_space, _box(Vector3(0.07, 0.02, 0.05)), Vector3(side * 0.05, 0.3, 0.09), top.color2).rotation.z = side * 0.4
	if bot_style == &"poodle":
		# A wide 1950s swing skirt with a poodle patch.
		var swing := _cloth_mesh(_torso_space, _cone(0.12, 0.26, 0.2), Vector3(0, -0.06, 0), _cloth(bottom))
		swing.scale = Vector3(1, 1, 0.9)
		_cloth_mesh(_torso_space, _sphere(0.035), Vector3(0.08, -0.1, 0.2), bottom.color2).scale = Vector3(1.3, 1, 0.3)
	if bot_style == &"kilt":
		var skirt := _cloth_mesh(_torso_space, _cone(0.13, 0.2, 0.16), Vector3(0, -0.04, 0), _cloth(bottom))
		skirt.scale = Vector3(1, 1, 0.85)
	if hat != null:
		_hat(hat)
	if glasses != null and glasses.style != &"none":
		_glasses(glasses)


func _hat(h: CosmeticData) -> void:
	var col: Color = _cloth(h)
	var top := Vector3(0, 0.23, 0)
	match h.style:
		&"cap":
			_cloth_mesh(_head_space, _hemisphere(0.15), top + Vector3(0, -0.02, 0), col)
			_cloth_mesh(_head_space, _box(Vector3(0.16, 0.018, 0.12)), top + Vector3(0, -0.02, 0.15), col.darkened(0.2))
		&"beanie":
			_cloth_mesh(_head_space, _hemisphere(0.155), top + Vector3(0, -0.03, 0), col).scale = Vector3(1, 1.25, 1)
			_cloth_mesh(_head_space, _cylinder(0.156, 0.05), top + Vector3(0, -0.03, 0), col.darkened(0.15))
			_cloth_mesh(_head_space, _sphere(0.045), top + Vector3(0, 0.17, 0), h.color2)
		&"hardhat":
			_cloth_mesh(_head_space, _hemisphere(0.16), top + Vector3(0, -0.02, 0), col)
			_cloth_mesh(_head_space, _cylinder(0.2, 0.02), top + Vector3(0, -0.02, 0.01), col.darkened(0.1))
			_cloth_mesh(_head_space, _box(Vector3(0.025, 0.02, 0.3)), top + Vector3(0, 0.13, 0), col.lightened(0.2))
		&"cowboy":
			_cloth_mesh(_head_space, _cylinder(0.3, 0.02), top + Vector3(0, 0.0, 0), col.darkened(0.12))
			_cloth_mesh(_head_space, _cone(0.11, 0.13, 0.13), top + Vector3(0, 0.07, 0), col)
			_cloth_mesh(_head_space, _cylinder(0.132, 0.025), top + Vector3(0, 0.02, 0), h.color2)
		&"tophat":
			_cloth_mesh(_head_space, _cylinder(0.21, 0.02), top + Vector3(0, 0.0, 0), col)
			_cloth_mesh(_head_space, _cylinder(0.12, 0.26), top + Vector3(0, 0.13, 0), col)
			_cloth_mesh(_head_space, _cylinder(0.123, 0.04), top + Vector3(0, 0.04, 0), h.color2)
		&"fedora":
			# The mid-century dad hat: a pinched crown and a short brim.
			_cloth_mesh(_head_space, _cylinder(0.23, 0.02), top + Vector3(0, 0.0, 0.01), col.darkened(0.1))
			_cloth_mesh(_head_space, _cone(0.13, 0.145, 0.12), top + Vector3(0, 0.07, 0), col).scale = Vector3(1, 1, 0.85)
			_cloth_mesh(_head_space, _cylinder(0.147, 0.03), top + Vector3(0, 0.03, 0), h.color2)
		&"bucket":
			_cloth_mesh(_head_space, _cone(0.12, 0.17, 0.12), top + Vector3(0, 0.03, 0), col)
			_cloth_mesh(_head_space, _cone(0.17, 0.22, 0.03), top + Vector3(0, -0.035, 0), h.color2)


func _glasses(g: CosmeticData) -> void:
	var eye_y: float = EYE_Y
	match g.style:
		&"round", &"monocle":
			var sides: Array[float] = [-1.0, 1.0]
			if g.style == &"monocle":
				sides = [1.0]
			for side: float in sides:
				var ring := _cloth_mesh(_head_space, _torus(0.028, 0.036), Vector3(side * 0.05, eye_y, 0.14), g.color)
				ring.rotation.x = PI * 0.5
			if g.style == &"round":
				_cloth_mesh(_head_space, _box(Vector3(0.03, 0.006, 0.006)), Vector3(0, eye_y, 0.145), g.color)
		&"shades":
			_cloth_mesh(_head_space, _box(Vector3(0.19, 0.05, 0.02)), Vector3(0, eye_y, 0.14), g.color)
		&"ski":
			_cloth_mesh(_head_space, _cylinder(0.152, 0.035), Vector3(0, eye_y, 0), g.color)
			_cloth_mesh(_head_space, _box(Vector3(0.2, 0.07, 0.03)), Vector3(0, eye_y, 0.14), g.color2)
		&"cateye":
			for side: float in [-1.0, 1.0]:
				var lens := _cloth_mesh(_head_space, _box(Vector3(0.07, 0.04, 0.02)), Vector3(side * 0.05, eye_y, 0.14), g.color)
				lens.rotation.z = side * 0.25
				_cloth_mesh(_head_space, _box(Vector3(0.025, 0.02, 0.02)), Vector3(side * 0.09, eye_y + 0.025, 0.14), g.color2).rotation.z = side * 0.6
		&"heart":
			for side: float in [-1.0, 1.0]:
				_cloth_mesh(_head_space, _sphere(0.032), Vector3(side * 0.05, eye_y, 0.145), g.color).scale = Vector3(1, 0.9, 0.4)


# --- helpers -------------------------------------------------------------------


func _cloth(c: CosmeticData) -> Color:
	if c == null:
		return color
	return color if c.player_tint else c.color


func _cloth_mesh(parent: Node3D, mesh: Mesh, at: Vector3, c: Color) -> MeshInstance3D:
	var mi := _mesh(parent, mesh, at, c)
	mi.set_meta(&"cloth", true)
	return mi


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
	for g: GeometryInstance3D in _geo:
		if is_instance_valid(g):
			g.transparency = f
