class_name CameraDirector
extends RefCounted
## The camera's special moves on top of the follow camera that Diorama.update
## sets every frame (call apply() right after it): the shift intro (a fly
## around the house while its windows go dark), the dawn outro (pull back to
## the yard, the van drives off), trauma shake on loud sounds, a zoom punch on
## an expensive fall, a cut to the monster when it catches you. View only:
## House feeds it events, it never touches the sim. Shake and cuts respect
## SettingsManager.camera_shake / camera_flashes.

var diorama: Diorama
var layout: HouseLayout
## 0..1; the shake is trauma squared.
var trauma: float = 0.0

var _intro_t: float = -1.0
var _intro_len: float = 6.0
var _dark_order: PackedInt32Array = PackedInt32Array()
var _outro_t: float = -1.0
var _outro_len: float = 4.5
var _cut_t: float = -1.0
var _cut_len: float = 0.6
var _cut_at: Vector3 = Vector3.ZERO
var _punch: float = 0.0
var _punch_at: Vector3 = Vector3.ZERO
var _noise := FastNoiseLite.new()
var _t: float = 0.0


func _init(p_diorama: Diorama, p_layout: HouseLayout) -> void:
	diorama = p_diorama
	layout = p_layout
	_noise.frequency = 2.5


# --- intro -------------------------------------------------------------------


func start_intro(seconds: float) -> void:
	diorama.roof_shown = true
	diorama.roof_fade = 0.0
	_intro_len = seconds
	_intro_t = 0.0
	# The windows go dark in a shuffled but fixed order.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(layout.resource_path) if not layout.resource_path.is_empty() else 7
	_dark_order = PackedInt32Array(range(layout.rooms.size()))
	for i: int in range(_dark_order.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = _dark_order[i]
		_dark_order[i] = _dark_order[j]
		_dark_order[j] = tmp


func intro_active() -> bool:
	return _intro_t >= 0.0 and _intro_t < _intro_len


## 0..1 through the intro (1 when there is none).
func intro_progress() -> float:
	return clampf(_intro_t / _intro_len, 0.0, 1.0) if _intro_t >= 0.0 else 1.0


## Skipping jumps to the hand-back to the follow camera.
func skip_intro() -> void:
	if intro_active():
		_intro_t = maxf(_intro_t, _intro_len - 1.0)


## The rooms still lit during the intro: all at first, then one by one dark.
func intro_lit_rooms() -> PackedInt32Array:
	var out := PackedInt32Array()
	var n: int = _dark_order.size()
	var p: float = clampf((_intro_t - 1.2) / maxf(_intro_len - 2.6, 0.1), 0.0, 1.0)
	var dark: int = floori(p * n)
	for k: int in range(dark, n):
		out.append(_dark_order[k])
	return out


# --- outro and moments ---------------------------------------------------------


func start_outro(seconds: float) -> void:
	_outro_len = seconds
	_outro_t = 0.0


func outro_progress() -> float:
	return clampf(_outro_t / _outro_len, 0.0, 1.0) if _outro_t >= 0.0 else 0.0


## A loud sound: add trauma.
func shake(amount: float) -> void:
	trauma = minf(1.0, trauma + amount)


## An expensive fall: the camera leans in for a moment.
func punch(at: Vector3) -> void:
	_punch = 1.0
	_punch_at = at


## Cut to a close-up of something (the monster catching you) for `seconds`.
func cut_to(at: Vector3, seconds: float) -> void:
	if not SettingsManager.camera_flashes:
		return
	_cut_at = at
	_cut_len = seconds
	_cut_t = 0.0


# --- per frame ---------------------------------------------------------------


## Moves the camera from where Diorama.update put it (the follow shot).
func apply(delta: float) -> void:
	var cam: Camera3D = diorama.camera
	# The roof is on for the fly-arounds, off while playing (the camera looks
	# down into the rooms through it).
	diorama.roof_shown = _intro_t >= 0.0 or _outro_t >= 0.0
	_t += delta
	var follow: Transform3D = cam.global_transform
	var t: Transform3D = follow
	if _intro_t >= 0.0:
		_intro_t += delta
		if _intro_t < _intro_len:
			var hand_back: float = smoothstep(_intro_len - 1.4, _intro_len, _intro_t)
			t = _intro_shot(_intro_t / _intro_len).interpolate_with(follow, hand_back)
		else:
			_intro_t = -1.0
	if _outro_t >= 0.0:
		_outro_t += delta
		t = follow.interpolate_with(_outro_shot(), smoothstep(0.0, 1.6, _outro_t))
	if _cut_t >= 0.0:
		_cut_t += delta
		if _cut_t < _cut_len:
			var k: float = minf(smoothstep(0.0, 0.12, _cut_t), 1.0 - smoothstep(_cut_len - 0.15, _cut_len, _cut_t))
			var close := Transform3D(Basis.IDENTITY, _cut_at + Vector3(0.25, 0.55, 1.5)).looking_at(_cut_at + Vector3(0, 0.6, 0), Vector3.UP)
			t = t.interpolate_with(close, k)
		else:
			_cut_t = -1.0
	if _punch > 0.0:
		_punch = move_toward(_punch, 0.0, delta * 1.8)
		var lean: float = sin(_punch * PI) * 0.9
		t.origin = t.origin.move_toward(_punch_at, lean)
	trauma = move_toward(trauma, 0.0, delta * 1.5)
	if SettingsManager.camera_shake and trauma > 0.0:
		var s: float = trauma * trauma
		t.origin += Vector3(_noise.get_noise_2d(_t * 40.0, 0.0), _noise.get_noise_2d(0.0, _t * 40.0), 0.0) * s * 0.18
		t.basis = t.basis * Basis(Vector3.FORWARD, _noise.get_noise_2d(_t * 30.0, 50.0) * s * 0.05)
	cam.global_transform = t


## The fly-around: a wide shot from the front left, arcing to the front right.
func _intro_shot(p: float) -> Transform3D:
	var x0: float = View3D.m(layout.house_x0())
	var x1: float = View3D.m(layout.house_x1())
	var ground: float = -View3D.m(layout.floor_y[0])
	var top: float = ground + View3D.m(layout.room_height(0)) * layout.storeys() + 0.6
	var centre := Vector3((x0 + x1) * 0.5, (ground + top) * 0.5, View3D.lane_back(layout.lanes() - 1) * 0.5)
	var radius: float = maxf((x1 - x0) * 0.85, 7.5)
	var a: float = deg_to_rad(lerpf(-38.0, 30.0, smoothstep(0.0, 1.0, p)))
	var eye := centre + Vector3(sin(a) * radius, (top - ground) * 0.55 + 0.8, cos(a) * radius)
	return Transform3D(Basis.IDENTITY, eye).looking_at(centre, Vector3.UP)


## The dawn outro: the yard and the van, the house behind.
func _outro_shot() -> Transform3D:
	var van := Vector3(View3D.m(layout.van_x()), -View3D.m(layout.floor_y[0]), View3D.lane_z(0))
	var eye := van + Vector3(2.4, 1.6, 5.5)
	return Transform3D(Basis.IDENTITY, eye).looking_at(van + Vector3(0.8, 0.6, 0), Vector3.UP)
