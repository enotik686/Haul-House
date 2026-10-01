class_name HouseLayout
extends Resource
## A house as data: storeys, rooms in depth lanes, staircases and doorways,
## plus the yard with the van. The sim surfaces, the fog rooms, monster spawns
## and creak points all come from here (pure functions), and the diorama
## builds the 3D house from the same data. A new house = a new layout .tres.
##
## Coordinates are house pixels: x to the right, y down, storey floors at
## floor_y[storey] (0 = ground, negative = higher). Lane 0 is the front row of
## rooms (next to the street, the van), lane 1 behind it, and so on.

@export var floor_y: PackedFloat32Array = PackedFloat32Array([0.0, -280.0])
## Height of the top storey's rooms (lower ones reach the next floor).
@export var top_height: float = 280.0
@export var rooms: Array[RoomData] = []
@export var stairs: Array[StairData] = []
@export var doors: Array[DoorData] = []
## Storeys (above the ground floor) with a window in the house's outer wall on
## the van side, front row: things (and people) can go out of it into the yard.
@export var throw_windows: PackedInt32Array = PackedInt32Array()
## The same on the far side of the house; the ground floor then gets a back
## door into a yard there too (so whoever jumps out can come back in).
@export var throw_windows_right: PackedInt32Array = PackedInt32Array()
## The room with the fuse box (index into rooms; -1 = the ground-floor room
## deepest in the house and farthest from the van, see fuse_room_index).
@export var fuse_room: int = -1
@export_group("Yard")
## The van stands this far left of the house; players start at spawn_gap.
@export var van_gap: float = 420.0
@export var spawn_gap: float = 150.0
## The yard floor starts this far left of the van.
@export var yard_extra: float = 360.0
@export_group("Look")
@export var facade_color: Color = Color(0.42, 0.36, 0.33)
@export var roof_color: Color = Color(0.25, 0.18, 0.2)
## Nature props in the yard: "model_name@x" (x in house pixels, left of the house is negative).
@export var yard_props: PackedStringArray = PackedStringArray()

## Floor scraps narrower than this (next to a stairwell) are left out.
const MIN_FLOOR: float = 100.0
## How high a throw window is from its floor (px): feet in it pass the wall.
const WINDOW_H: float = 150.0
## The sill of a throw window (px): a jump clears it (out you go), walking
## does not; a thrown thing goes over it.
const SILL_H: float = 50.0


func storeys() -> int:
	return floor_y.size()


func lanes() -> int:
	var n: int = 1
	for r: RoomData in rooms:
		n = maxi(n, r.lane + 1)
	return n


func room_height(storey: int) -> float:
	if storey + 1 < floor_y.size():
		return floor_y[storey] - floor_y[storey + 1]
	return top_height


## Left and right end of the whole house.
func house_x0() -> float:
	var x: float = INF
	for r: RoomData in rooms:
		x = minf(x, r.x0)
	return x


func house_x1() -> float:
	var x: float = -INF
	for r: RoomData in rooms:
		x = maxf(x, r.x1)
	return x


## Extent [x0, x1] of the rooms of one storey in one lane (empty = none).
func row(storey: int, lane: int) -> Vector2:
	var out := Vector2(INF, -INF)
	for r: RoomData in rooms:
		if r.storey == storey and r.lane == lane:
			out = Vector2(minf(out.x, r.x0), maxf(out.y, r.x1))
	return out


func van_x() -> float:
	return house_x0() - van_gap


func spawn_point() -> Vector2:
	return Vector2(house_x0() - spawn_gap, floor_y[0])


## Items entering this rect (lane 0) are loaded into the van.
func delivery_zone() -> Rect2:
	return Rect2(van_x() - 125.0, floor_y[0] - 170.0, 250.0, 200.0)


## Floor pieces of a row (storey, lane): the row minus the stairwells of the
## staircases arriving from below (a stair's top meets the floor on the far
## side of its hole). Scraps narrower than MIN_FLOOR are dropped.
func floor_spans(storey: int, lane: int) -> Array[Vector2]:
	var r: Vector2 = row(storey, lane)
	var out: Array[Vector2] = []
	if r.x > r.y:
		return out
	out.append(r)
	for st: StairData in stairs:
		if st.lane != lane or st.storey + 1 != storey:
			continue
		var a: float = minf(st.x_bottom, st.x_top)
		var b: float = maxf(st.x_bottom, st.x_top)
		var next: Array[Vector2] = []
		for s: Vector2 in out:
			if b <= s.x or a >= s.y:
				next.append(s)
				continue
			# A piece the stairs arrive on always stays.
			var top_left: bool = st.x_top < st.x_bottom
			# The piece beside the stair foot, cut off at the outer wall, could only
			# be reached by a jump: it becomes part of the stairwell.
			if (a - s.x >= MIN_FLOOR and (top_left or s.x > r.x)) or top_left:
				next.append(Vector2(s.x, a))
			if (s.y - b >= MIN_FLOOR and (not top_left or s.y < r.y)) or not top_left:
				next.append(Vector2(b, s.y))
		out = next
	return out


## Floors, stairs, walls and doorways for CarrySim. Rows are open inside
## (rooms side by side share a doorway); a row ends in a wall, except the
## front row of the ground floor, which opens to the yard (the front door).
## The far end of the back yard (only with windows on the far side).
func back_yard_x1() -> float:
	return house_x1() + yard_extra


## Depth (MoverState.depth) geometry, shared with the 3D view: depth 0 is the
## walking line, 1 is DEPTH_UNIT_M further in (just before the back wall).
const M_PER_PX: float = 0.007
const DEPTH_UNIT_M: float = 1.62
## Furniture stands against the back wall at most this deep (the view squeezes it).
const PROP_DEPTH_M: float = 1.25
## The opening between two rooms of a row reaches this deep; the rest is wall.
const SIDE_OPEN: float = 0.5
## A staircase fills the back of the room from this depth.
const STAIR_BAND: float = 0.5
## The yard is a narrow path (owner request 2026-09-30): only this deep
## (MoverState.depth); the van stands behind it, its drop frame on the path.
const YARD_DEPTH: float = 0.3
## Depth an outer-wall door or window reaches (the diorama's 0.42 m half width).
const OUTER_OPEN: float = 0.3
## Under a flight you can walk where it is at least this high (px).
const HEADROOM: float = 150.0
## Walls, railings and the low end of a flight: taller than any jump, lower
## than a storey (a block must not reach the floor above).
const WALL_H: float = 200.0
## The railing upstairs along a stairwell: waist high, a jump clears it (and
## you drop down the stairwell: a shortcut that hurts a little and is heard).
const RAIL_H: float = 60.0
## Props that never block: flat, small or on the wall.
const NO_BLOCK: PackedStringArray = ["rug", "Upper", "Mirror", "lamp", "Wall", "bear", "plant", "trashcan", "speaker"]
static var _prop_sizes: Dictionary = {}


static func prop_size(model: String) -> Array:
	if _prop_sizes.is_empty():
		var f := FileAccess.open("res://resources/prop_sizes.json", FileAccess.READ)
		if f != null:
			_prop_sizes = JSON.parse_string(f.get_as_text())
	return _prop_sizes.get(model, [])


## Doorway gaps in a room's back wall (px); furniture keeps out of them.
func door_gaps(r: RoomData) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for d: DoorData in doors:
		if d.lane == r.lane and d.storey == r.storey and d.x > r.x0 and d.x < r.x1:
			out.append(Vector2(d.x - d.half_width - 17.0, d.x + d.half_width + 17.0))
	return out


## What stops a walker in depth: [x0, x1, depth0, depth1, floor y, lane,
## height] for
## furniture (from resources/prop_sizes.json, as the view places it), the walls
## between rooms of a row (open only near the front) and the space under a
## staircase.
func blocks() -> Array[Array]:
	var out: Array[Array] = _base_blocks()
	# The hiding wardrobes stand against the back wall like furniture.
	for h: Dictionary in hide_spots():
		if h["kind"] == &"wardrobe":
			out.append([float(h["x"]) - HIDE_HALF, float(h["x"]) + HIDE_HALF, 0.72, 2.0, float(h["y"]), int(h["lane"]), WALL_H])
	return out


func _base_blocks() -> Array[Array]:
	var out: Array[Array] = []
	# The yard: a narrow path along the house, the van and the lawn behind it.
	var yard_x0: float = van_x() - 125.0 - yard_extra
	out.append([yard_x0 - 50.0, house_x0() - 12.0, YARD_DEPTH, 2.0, floor_y[0], 0, WALL_H])
	if not throw_windows_right.is_empty():
		out.append([house_x1() + 12.0, back_yard_x1() + 50.0, YARD_DEPTH, 2.0, floor_y[0], 0, WALL_H])
	return out + _house_blocks()


func _house_blocks() -> Array[Array]:
	var out: Array[Array] = []
	# Openings in the outer walls of the front row (the front door, the back
	# door, throw windows) are only as wide as the diorama draws them: deeper
	# in, the wall beside them stops you (else you walked out through it).
	for storey: int in floor_y.size():
		var r: Vector2 = row(storey, 0)
		if r.x > r.y:
			continue
		var y: float = floor_y[storey]
		if storey == 0 or throw_windows.has(storey):
			out.append([r.x - 10.0, r.x + 10.0, OUTER_OPEN, 2.0, y, 0, WALL_H])
		if (storey == 0 and not throw_windows_right.is_empty()) or throw_windows_right.has(storey):
			out.append([r.y - 10.0, r.y + 10.0, OUTER_OPEN, 2.0, y, 0, WALL_H])
	for r: RoomData in rooms:
		var y: float = floor_y[r.storey]
		var gaps: Array[Vector2] = door_gaps(r)
		for spec: String in r.props:
			var parts: PackedStringArray = spec.split("@")
			var skip: bool = false
			for n: String in NO_BLOCK:
				skip = skip or parts[0].containsn(n)
			var size: Array = prop_size(parts[0])
			if skip or size.size() < 4 or float(size[2]) < 0.15:
				continue
			var sc: float = float(parts[2]) if parts.size() > 2 else 1.0
			var x0: float = r.x0 + float(parts[1]) + float(size[0]) * sc / M_PER_PX
			var x1: float = x0 + float(size[1]) * sc / M_PER_PX
			# Over the stairwell there is no floor to stand on.
			if not on_floor(r.storey, r.lane, x0, x1):
				continue
			var in_gap: bool = false
			for g: Vector2 in gaps:
				in_gap = in_gap or (x0 < g.y and x1 > g.x)
			if in_gap:
				continue
			var depth_m: float = minf(float(size[3]) * sc, PROP_DEPTH_M)
			out.append([x0, x1, 1.0 - depth_m / DEPTH_UNIT_M + 0.08, 2.0, y, r.lane, minf(float(size[2]) * sc / M_PER_PX, WALL_H)])
		# The wall to the next room of the row.
		for o: RoomData in rooms:
			if o.lane == r.lane and o.storey == r.storey and is_equal_approx(o.x0, r.x1):
				out.append([r.x1 - 8.0, r.x1 + 8.0, SIDE_OPEN, 2.0, y, r.lane, WALL_H])
	for st: StairData in stairs:
		var a: float = minf(st.x_bottom, st.x_top)
		var b: float = maxf(st.x_bottom, st.x_top)
		# Under a flight: blocked where it is too low to stand (open at the foot,
		# where you step on; the high end has headroom to walk under).
		var rise: float = floor_y[st.storey] - floor_y[st.storey + 1]
		var low: float = absf(st.x_top - st.x_bottom) * clampf(HEADROOM / rise, 0.0, 1.0)
		if st.x_bottom < st.x_top:
			out.append([st.x_bottom + 26.0, st.x_bottom + low, STAIR_BAND - 0.12, 2.0, floor_y[st.storey], st.lane, WALL_H])
		else:
			out.append([st.x_bottom - low, st.x_bottom - 26.0, STAIR_BAND - 0.12, 2.0, floor_y[st.storey], st.lane, WALL_H])
		# Upstairs a railing along the stairwell: the flight is reached at the back.
		out.append([minf(st.x_bottom, st.x_top), maxf(st.x_bottom, st.x_top), -2.0, STAIR_BAND - 0.12, floor_y[st.storey + 1], st.lane, RAIL_H])
	return out


func build_surfaces() -> WalkSurfaces:
	var s := WalkSurfaces.new()
	var yard_x0: float = van_x() - 125.0 - yard_extra
	for storey: int in storeys():
		var y: float = floor_y[storey]
		var h: float = room_height(storey)
		for lane: int in lanes():
			var r: Vector2 = row(storey, lane)
			if r.x > r.y:
				continue
			var open_front: bool = storey == 0 and lane == 0
			var open_back: bool = open_front and not throw_windows_right.is_empty()
			for span: Vector2 in floor_spans(storey, lane):
				var from_x: float = yard_x0 if open_front and is_equal_approx(span.x, r.x) else span.x
				var to_x: float = back_yard_x1() if open_back and is_equal_approx(span.y, r.y) else span.y
				s.add_floor(Vector2(from_x, y), Vector2(to_x, y), lane)
			if open_front:
				s.add_wall(yard_x0, y - h, y + 10.0, lane)
			elif lane == 0 and throw_windows.has(storey):
				# A throw window: only the wall above it blocks.
				s.add_wall(r.x, y - h, y - WINDOW_H, lane)
				s.add_wall(r.x, y - SILL_H, y + 10.0, lane)
				s.add_window(r.x, y, lane)
			else:
				s.add_wall(r.x, y - h, y + 10.0, lane)
			if open_back:
				s.add_wall(back_yard_x1(), y - h, y + 10.0, lane)
			elif lane == 0 and throw_windows_right.has(storey):
				s.add_wall(r.y, y - h, y - WINDOW_H, lane)
				s.add_wall(r.y, y - SILL_H, y + 10.0, lane)
				s.add_window(r.y, y, lane)
			else:
				s.add_wall(r.y, y - h, y + 10.0, lane)
	for st: StairData in stairs:
		s.add_stairs(Vector2(st.x_bottom, floor_y[st.storey]), Vector2(st.x_top, floor_y[st.storey + 1]), st.lane)
	for d: DoorData in doors:
		s.add_door(d.x, floor_y[d.storey], d.lane, d.lane + 1, d.half_width)
	for b: Array in blocks():
		s.add_block(b[0], b[1], b[2], b[3], b[4], b[5], b[6])
	# Tiled floors are slippery (kitchens, bathrooms): WalkSurfaces.slick_at.
	for r: RoomData in rooms:
		if r.floor_style == &"tiles":
			s.add_slick(r.x0, r.x1, floor_y[r.storey], r.lane)
	return s


## Fog rooms: [Rect2, lane] per room, same order as `rooms`.
func room_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r: RoomData in rooms:
		out.append(r.rect(floor_y[r.storey], room_height(r.storey)))
	return out


## Index of the room a feet point stands in (-1 = outside).
func room_at(feet: Vector2, lane: int) -> int:
	for i: int in rooms.size():
		var r: RoomData = rooms[i]
		if r.lane != lane or feet.x < r.x0 or feet.x > r.x1:
			continue
		var fy: float = floor_y[r.storey]
		if feet.y <= fy + 4.0 and feet.y > fy - room_height(r.storey) + 4.0:
			return i
	return -1


## A floor point in the middle of every room (monster spawns, creaks): the
## middle of the widest floor piece inside the room (stairwells have none).
func room_centers() -> PackedVector2Array:
	var out := PackedVector2Array()
	for r: RoomData in rooms:
		var best := Vector2((r.x0 + r.x1) * 0.5, (r.x0 + r.x1) * 0.5)
		var best_w: float = -1.0
		for span: Vector2 in floor_spans(r.storey, r.lane):
			var a: float = maxf(span.x, r.x0)
			var b: float = minf(span.y, r.x1)
			if b - a > best_w:
				best_w = b - a
				best = Vector2(a, b)
		out.append(Vector2((best.x + best.y) * 0.5, floor_y[r.storey]))
	return out


## True when two rooms share a wall with a way through: side by side in one
## row of one storey, or one behind the other with a doorway between them.
## Voices carry muffled into such a room (VoiceMath.proximity_gain).
func rooms_adjacent(a: int, b: int) -> bool:
	if a < 0 or b < 0 or a == b or a >= rooms.size() or b >= rooms.size():
		return false
	var ra: RoomData = rooms[a]
	var rb: RoomData = rooms[b]
	if ra.storey != rb.storey:
		return false
	if ra.lane == rb.lane:
		return absf(ra.x1 - rb.x0) < 1.0 or absf(rb.x1 - ra.x0) < 1.0
	if absi(ra.lane - rb.lane) != 1:
		return false
	var front: int = mini(ra.lane, rb.lane)
	for d: DoorData in doors:
		if d.lane == front and d.storey == ra.storey and d.x >= maxf(ra.x0, rb.x0) and d.x <= minf(ra.x1, rb.x1):
			return true
	return false


func room_lanes() -> PackedInt32Array:
	var out := PackedInt32Array()
	for r: RoomData in rooms:
		out.append(r.lane)
	return out


## Where the sleeping monster's eyes blink: the top storey's deepest room.
func attic_point() -> Vector2:
	var top: int = storeys() - 1
	var best: RoomData = null
	for r: RoomData in rooms:
		if r.storey == top and (best == null or r.lane > best.lane):
			best = r
	if best == null:
		return Vector2.ZERO
	return Vector2((best.x0 + best.x1) * 0.5, floor_y[top] - room_height(top) * 0.5)


## The fuse box's room: fuse_room, or on the ground floor the deepest row's
## room farthest from the van (a trip into the dark house, not a step).
func fuse_room_index() -> int:
	if fuse_room >= 0 and fuse_room < rooms.size():
		return fuse_room
	var best: int = -1
	for i: int in rooms.size():
		var r: RoomData = rooms[i]
		if r.storey != 0:
			continue
		if best < 0 or r.lane > rooms[best].lane or (r.lane == rooms[best].lane and r.x1 > rooms[best].x1):
			best = i
	return best


## Feet point in front of the fuse box (the middle of its room's floor).
func fuse_point() -> Vector2:
	var i: int = fuse_room_index()
	return room_centers()[i] if i >= 0 else spawn_point()


func fuse_lane() -> int:
	var i: int = fuse_room_index()
	return rooms[i].lane if i >= 0 else 0


## Hiding spots (Phase 15A.3a): a wardrobe in every other room with room for it
## (against the back wall, clear of doorways, stairs and furniture) and bushes
## in the yard(s). Each: {x, y (floor), lane, kind (&"wardrobe" / &"bush")}.
## The same list for the sim (CarrySim.hides), the view and the blocks.
const HIDE_HALF: float = 34.0
const HIDE_EVERY: int = 2

func hide_spots() -> Array[Dictionary]:
	if not _hide_cache.is_empty():
		return _hide_cache
	var out: Array[Dictionary] = []
	var base: Array[Array] = _base_blocks()
	for i: int in rooms.size():
		if i % HIDE_EVERY != 1:
			continue
		var r: RoomData = rooms[i]
		var y: float = floor_y[r.storey]
		for x: float in [r.x0 + 60.0, r.x1 - 60.0, (r.x0 + r.x1) * 0.5]:
			if _hide_fits(r, x, y, base):
				out.append({"x": x, "y": y, "lane": r.lane, "kind": &"wardrobe"})
				break
	# Bushes: in the yard past the van (clear of the gear rack between the van
	# and the house), and in the back yard if there is one.
	out.append({"x": van_x() - 125.0 - 110.0, "y": floor_y[0], "lane": 0, "kind": &"bush"})
	if not throw_windows_right.is_empty():
		out.append({"x": house_x1() + 170.0, "y": floor_y[0], "lane": 0, "kind": &"bush"})
	_hide_cache = out
	return out


var _hide_cache: Array[Dictionary] = []


func _hide_fits(r: RoomData, x: float, y: float, base: Array[Array]) -> bool:
	if x - HIDE_HALF < r.x0 + 12.0 or x + HIDE_HALF > r.x1 - 12.0:
		return false
	# On real floor (not over a stairwell).
	var on_floor: bool = false
	for span: Vector2 in floor_spans(r.storey, r.lane):
		on_floor = on_floor or (x - HIDE_HALF >= span.x and x + HIDE_HALF <= span.y)
	if not on_floor:
		return false
	for g: Vector2 in door_gaps(r):
		if x + HIDE_HALF > g.x and x - HIDE_HALF < g.y:
			return false
	for st: StairData in stairs:
		if st.lane != r.lane or (st.storey != r.storey and st.storey + 1 != r.storey):
			continue
		if x + HIDE_HALF > minf(st.x_bottom, st.x_top) - 30.0 and x - HIDE_HALF < maxf(st.x_bottom, st.x_top) + 30.0:
			return false
	for b: Array in base:
		if int(b[5]) == r.lane and absf(float(b[4]) - y) < 1.0 and float(b[1]) > x - HIDE_HALF and float(b[0]) < x + HIDE_HALF and float(b[3]) > 0.7:
			return false
	return true


## The lair: the top storey's deepest room, where the first monster sleeps
## (attic_point) and the treasure lies (-1 = none).
func lair_room() -> int:
	var top: int = storeys() - 1
	var best: int = -1
	for i: int in rooms.size():
		if rooms[i].storey == top and (best < 0 or rooms[i].lane > rooms[best].lane):
			best = i
	return best


## Does real floor (not the stairwell) carry everything between x0 and x1?
func on_floor(storey: int, lane: int, x0: float, x1: float) -> bool:
	for s: Vector2 in floor_spans(storey, lane):
		if x0 >= s.x - 2.0 and x1 <= s.y + 2.0:
			return true
	return false
