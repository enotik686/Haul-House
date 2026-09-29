class_name Fog
extends Node2D
## Fog of war: a full-house quad with fog.gdshader. Only rooms with a player are
## visible, the rest is dimmed (GameBalance.dim_other_rooms), with a light
## circle around each player (GameBalance.light_radius). Rooms are Rect2 in
## house space; `room_of` is also used to hide the monster in dark rooms.

const SHADER: Shader = preload("res://assets/shaders/fog.gdshader")
const MAX_ROOMS: int = 16
const MAX_LIGHTS: int = 4
## Room of a body is taken at this height above its feet (chest level).
const BODY_PROBE: float = 28.0
## Light centers sit at head height.
const LIGHT_LIFT: float = 34.0

var rooms: Array[Rect2] = []
var lit: PackedByteArray = PackedByteArray()
var _bounds: Rect2 = Rect2()


func setup(p_rooms: Array[Rect2], balance: GameBalance) -> void:
	rooms = p_rooms.slice(0, MAX_ROOMS)
	lit.resize(rooms.size())
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	var packed := PackedVector4Array()
	for r: Rect2 in rooms:
		packed.append(Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
		_bounds = r if _bounds.size == Vector2.ZERO else _bounds.merge(r)
	packed.resize(MAX_ROOMS)
	mat.set_shader_parameter(&"rooms", packed)
	mat.set_shader_parameter(&"room_count", rooms.size())
	mat.set_shader_parameter(&"light_radius", balance.light_radius)
	mat.set_shader_parameter(&"dim_dark", balance.dim_other_rooms)
	material = mat
	queue_redraw()


## Index of the room containing a body with feet at `feet`, -1 = outside.
func room_of(feet: Vector2) -> int:
	var p: Vector2 = feet + Vector2(0.0, -BODY_PROBE)
	for i: int in rooms.size():
		if rooms[i].has_point(p):
			return i
	return -1


func is_visible_at(feet: Vector2) -> bool:
	var r: int = room_of(feet)
	return r < 0 or lit[r] == 1


## Lights follow the players; rooms with a player become lit. `scales` are
## per-player light radius multipliers (a flashlight), 1.0 if omitted.
func update_players(feet_points: Array[Vector2], scales: PackedFloat32Array = PackedFloat32Array()) -> void:
	lit.fill(0)
	var centers := PackedVector2Array()
	var light_rooms := PackedFloat32Array()
	for feet: Vector2 in feet_points.slice(0, MAX_LIGHTS):
		var r: int = room_of(feet)
		if r >= 0:
			lit[r] = 1
		centers.append(feet + Vector2(0.0, -LIGHT_LIFT))
		light_rooms.append(float(r))
	var lit_f := PackedFloat32Array()
	for v: int in lit:
		lit_f.append(float(v))
	lit_f.resize(MAX_ROOMS)
	var sc := PackedFloat32Array()
	for i: int in MAX_LIGHTS:
		sc.append(scales[i] if i < scales.size() else 1.0)
	centers.resize(MAX_LIGHTS)
	light_rooms.resize(MAX_LIGHTS)
	var mat := material as ShaderMaterial
	mat.set_shader_parameter(&"room_lit", lit_f)
	mat.set_shader_parameter(&"lights", centers)
	mat.set_shader_parameter(&"light_scale", sc)
	mat.set_shader_parameter(&"light_room", light_rooms)
	mat.set_shader_parameter(&"light_count", mini(feet_points.size(), MAX_LIGHTS))


func _draw() -> void:
	if rooms.is_empty():
		return
	draw_rect(_bounds.grow(4.0), Color.WHITE)
