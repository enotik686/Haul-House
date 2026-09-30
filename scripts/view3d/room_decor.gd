class_name RoomDecor
extends RefCounted
## Extra life for a diorama room, filled in the free wall space the layout
## leaves: framed portraits whose eyes follow the movers, wall lamps, small
## floor things (plants, boxes, books, a bin), cobwebs in the upper corners
## (always under the roof). Chosen by a seed from the room, so a house always looks
## the same. Never on stairs, doorways, the stairwell or listed props; floor
## things stay against the back wall, off the walking line. View only.

const WALL_POOL: PackedStringArray = ["portrait", "portrait", "lampWall", "bathroomMirror"]
const FLOOR_POOL: PackedStringArray = [
	"plantSmall1", "plantSmall2", "plantSmall3", "pottedPlant", "trashcan", "cardboardBoxOpen",
	"cardboardBoxClosed", "books", "speakerSmall", "radio", "bear", "pillowBlue", "lampRoundTable",
]
## Room-local clearance (house px) around doorways, stairs and props.
const GAP: float = 24.0
## Portrait colours (canvas backgrounds).
const CANVAS: Array[Color] = [Color(0.25, 0.3, 0.22), Color(0.35, 0.2, 0.18), Color(0.2, 0.22, 0.33), Color(0.33, 0.28, 0.18)]


## Dresses room `index` of the diorama. `taken` = world x intervals (Vector2)
## already used on this room's floor (props); returns the portrait eyes
## [{pupils: [MeshInstance3D], rest: [Vector3], room: int}].
static func dress(d: Diorama, group: Node3D, index: int, taken: Array[Vector2]) -> Array[Dictionary]:
	var l: HouseLayout = d.layout
	var r: RoomData = l.rooms[index]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/%d/%d/%d" % [r.name, r.lane, r.storey, int(r.x0)])
	var fy: float = -View3D.m(l.floor_y[r.storey])
	var h: float = View3D.m(l.room_height(r.storey))
	var zb: float = View3D.lane_back(r.lane) + Diorama.WALL_T
	var blocked: Array[Vector2] = taken.duplicate()
	# Doorways in the back wall, the side doorways, stairs on this storey.
	for door: DoorData in l.doors:
		if door.lane == r.lane and door.storey == r.storey:
			blocked.append(Vector2(View3D.m(door.x) - Diorama.DOOR_W * 0.5, View3D.m(door.x) + Diorama.DOOR_W * 0.5))
	for st: StairData in l.stairs:
		if st.lane == r.lane and (st.storey == r.storey or st.storey + 1 == r.storey):
			blocked.append(Vector2(View3D.m(minf(st.x_bottom, st.x_top)), View3D.m(maxf(st.x_bottom, st.x_top))))
	if r.window_at >= 0.0:
		var wx: float = lerpf(View3D.m(r.x0), View3D.m(r.x1), r.window_at)
		blocked.append(Vector2(wx - 0.3, wx + 0.3))
	var x0: float = View3D.m(r.x0 + 40.0)
	var x1: float = View3D.m(r.x1 - 40.0)
	var eyes: Array[Dictionary] = []
	# Wall things: 1-2 per room, at eye height on the back wall.
	var wall_n: int = 1 + (1 if View3D.m(r.x1 - r.x0) > 3.0 else 0)
	for k: int in wall_n:
		var x: float = _free_x(rng, x0, x1, 0.26, blocked)
		if is_nan(x):
			break
		blocked.append(Vector2(x - 0.26, x + 0.26))
		var what: String = WALL_POOL[rng.randi() % WALL_POOL.size()]
		var at := Vector3(x, fy + h * 0.6, zb + 0.01)
		if what == "portrait":
			eyes.append(_portrait(group, at, CANVAS[rng.randi() % CANVAS.size()], index))
		else:
			var n: Node3D = d.place_model("res://assets/models/furniture/%s.glb" % what, Vector3(x, fy + h * (0.55 if what == "lampWall" else 0.45), 0.0), 1.0, group)
			if n != null:
				n.position.z = zb + Diorama.model_box(n).size.z
				n.position.x -= Diorama.model_box(n).size.x * 0.5
	# Floor things against the back wall, only on real floor (not the stairwell).
	var spans: Array[Vector2] = []
	for sp: Vector2 in l.floor_spans(r.storey, r.lane):
		spans.append(Vector2(View3D.m(sp.x), View3D.m(sp.y)))
	for k: int in rng.randi_range(1, 3):
		var x: float = _free_x(rng, x0, x1, 0.22, blocked)
		if is_nan(x) or not _on_floor(x, spans):
			continue
		blocked.append(Vector2(x - 0.15, x + 0.25))
		var what: String = FLOOR_POOL[rng.randi() % FLOOR_POOL.size()]
		var n: Node3D = d.place_model("res://assets/models/furniture/%s.glb" % what, Vector3(x, fy, 0.0), 1.0, group)
		if n != null:
			n.position.z = zb + 0.02 + Diorama.model_box(n).size.z
	# Cobwebs in the upper back corners: always under the roof (top storey),
	# sometimes elsewhere.
	var attic: bool = r.storey == l.storeys() - 1 and l.storeys() >= 2
	for side: float in [0.0, 1.0]:
		if attic or rng.randf() < 0.35:
			var cx: float = View3D.m(r.x0) + 0.02 if side == 0.0 else View3D.m(r.x1) - 0.02
			_cobweb(group, Vector3(cx, fy + h - 0.02, zb + 0.02), side == 1.0)
	return eyes


## A random x in [x0, x1] whose half-width `half` clears every blocked interval.
static func _free_x(rng: RandomNumberGenerator, x0: float, x1: float, half: float, blocked: Array[Vector2]) -> float:
	for attempt: int in 12:
		var x: float = rng.randf_range(x0 + half, x1 - half)
		var ok: bool = x1 - x0 > half * 2.0
		for b: Vector2 in blocked:
			if x + half > b.x - View3D.m(GAP) and x - half < b.y + View3D.m(GAP):
				ok = false
				break
		if ok:
			return x
	return NAN


static func _on_floor(x: float, spans: Array[Vector2]) -> bool:
	for sp: Vector2 in spans:
		if x > sp.x + 0.15 and x < sp.y - 0.25:
			return true
	return false


## A gilded frame with a dark painted figure whose eyes follow you.
static func _portrait(group: Node3D, at: Vector3, canvas: Color, room: int) -> Dictionary:
	var frame := View3D.toon(View3D.mat(Color(0.62, 0.48, 0.2), 0.35))
	View3D.box(group, at + Vector3(-0.22, -0.28, 0.0), at + Vector3(0.22, 0.28, 0.03), frame)
	View3D.box(group, at + Vector3(-0.18, -0.24, 0.03), at + Vector3(0.18, 0.24, 0.035), View3D.mat(canvas))
	# The sitter: a dark bust.
	var bust := View3D.mat(canvas.darkened(0.55))
	View3D.box(group, at + Vector3(-0.12, -0.24, 0.035), at + Vector3(0.12, -0.04, 0.04), bust)
	var head := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.075
	s.height = 0.15
	head.mesh = s
	head.material_override = bust
	head.scale = Vector3(1, 1.15, 0.2)
	head.position = at + Vector3(0, 0.05, 0.04)
	group.add_child(head)
	var pupils: Array = []
	var rest: Array = []
	for side: float in [-1.0, 1.0]:
		var white := MeshInstance3D.new()
		var ws := SphereMesh.new()
		ws.radius = 0.018
		ws.height = 0.036
		white.mesh = ws
		white.material_override = View3D.glow(Color(0.95, 0.92, 0.8), 0.35)
		white.position = at + Vector3(side * 0.03, 0.07, 0.05)
		white.scale = Vector3(1, 0.8, 0.3)
		group.add_child(white)
		var pupil := MeshInstance3D.new()
		var ps := SphereMesh.new()
		ps.radius = 0.008
		ps.height = 0.016
		pupil.mesh = ps
		pupil.material_override = View3D.mat(Color(0.02, 0.02, 0.02))
		pupil.position = white.position + Vector3(0, 0, 0.006)
		group.add_child(pupil)
		pupils.append(pupil)
		rest.append(pupil.position)
	return {"pupils": pupils, "rest": rest, "room": room}


## A cobweb in a ceiling corner (a fan of threads with a few rings).
static func _cobweb(group: Node3D, corner: Vector3, right: bool) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.34, 0.34)
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = preload("res://assets/shaders/cobweb.gdshader")
	mi.material_override = m
	mi.position = corner + Vector3(-0.17 if right else 0.17, -0.17, 0.0)
	mi.scale.x = -1.0 if right else 1.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(mi)
