class_name WalkSurfaces
extends RefCounted
## Walkable floors, stairs and blocking walls of one house, in house pixels
## (y grows down). Pure data: House builds it from its Line2D nodes, tests
## build it directly.
##
## 2.5D rule: stairs stand along the back wall, so a body walking on a floor
## passes in front of them. A query only sees a stair when the caller allows
## it via `stairs_min_y`: stairs higher than that (smaller y) are ignored.
## Movers pass -INF while they are on the stairs or deliberately step on,
## INF otherwise; free items pass their own height, so they land on stairs
## below them but never on stairs above their head.
##
## Depth lanes: a house has a front row of rooms (lane 0) and rooms deeper in
## (lane 1, 2...). Every floor, stair and wall belongs to one lane and a query
## sees only its own lane. Doors link two lanes at an x on a floor: a body
## standing in a doorway can step through (see CarrySim, NavGraph).


## Result of a floor query.
class Hit:
	var y: float
	## Slope in radians: 0 = flat, negative = rises to the right.
	var angle: float
	var stairs: bool

	func _init(p_y: float, p_angle: float, p_stairs: bool) -> void:
		y = p_y
		angle = p_angle
		stairs = p_stairs


## Each floor is [left point, right point].
var _floors: Array[PackedVector2Array] = []
var _stairs: Array[PackedVector2Array] = []
## Each wall is (x, y_top, y_bottom): blocks bodies whose feet are in that span.
var _walls: Array[Vector3] = []
## Lane of each floor, stair and wall (same order as the lists above).
var _floor_lanes: PackedInt32Array = PackedInt32Array()
var _stairs_lanes: PackedInt32Array = PackedInt32Array()
var _wall_lanes: PackedInt32Array = PackedInt32Array()
## Each door: [x, floor y, lane a, lane b, half width].
var _doors: Array[Array] = []
## Throw windows in outer walls: [wall x, floor y, lane] (see HouseLayout).
var _windows: Array[Array] = []
## Things in the way in depth: [x0, x1, depth0, depth1, floor y, lane, height].
var _blocks: Array[Array] = []
## Doorways jammed shut right now (door index -> true): movers cannot pass,
## monsters still can (a house event, DoorJam).
var jammed: Dictionary[int, bool] = {}


func add_floor(a: Vector2, b: Vector2, lane: int = 0) -> void:
	if _add_segment(_floors, a, b):
		_floor_lanes.append(lane)


func add_stairs(a: Vector2, b: Vector2, lane: int = 0) -> void:
	if _add_segment(_stairs, a, b):
		_stairs_lanes.append(lane)


func add_wall(x: float, y_top: float, y_bottom: float, lane: int = 0) -> void:
	_walls.append(Vector3(x, minf(y_top, y_bottom), maxf(y_top, y_bottom)))
	_wall_lanes.append(lane)


## A window in an outer wall at `x` whose sill is the floor at `y` (the wall
## itself is added above it by the caller).
## `height` (px above the floor): a jump clears lower things.
func add_block(x0: float, x1: float, d0: float, d1: float, y: float, lane: int = 0, height: float = 200.0) -> void:
	_blocks.append([x0, x1, d0, d1, y, lane, height])


## True when a body at feet x (half width rx) and depth (half depth rd) on the
## floor at feet_y overlaps furniture, a wall between rooms or the stairs.
func blocked(x: float, depth: float, feet_y: float, lane: int, rx: float = 16.0, rd: float = 0.08) -> bool:
	for b: Array in _blocks:
		if b[5] == lane and feet_y < b[4] + 4.0 and feet_y > b[4] - b[6] and x + rx > b[0] and x - rx < b[1] and depth + rd > b[2] and depth - rd < b[3]:
			return true
	return false


func add_window(x: float, y: float, lane: int = 0) -> void:
	_windows.append([x, y, lane])


## The wall x of a throw window within `radius` of `feet` in `lane`, or NAN.
func window_near(feet: Vector2, lane: int, radius: float) -> float:
	for w: Array in _windows:
		if w[2] == lane and absf(feet.y - w[1]) < 8.0 and absf(feet.x - w[0]) <= radius:
			return w[0]
	return NAN


## A doorway between two lanes at `x` on the floor at height `y`.
func add_door(x: float, y: float, lane_a: int, lane_b: int, half_width: float = 28.0) -> void:
	_doors.append([x, y, lane_a, lane_b, half_width])


## Flights closed to movers (a rubble house event; monsters still climb),
## and whether the current query is for a mover (CarrySim.walk_body sets it).
var closed_stairs: Dictionary[int, bool] = {}
var mover_query: bool = false

## Slippery floor spans (tiles): [x0, x1, floor y, lane].
var _slick: Array[Array] = []

func add_slick(x0: float, x1: float, y: float, lane: int) -> void:
	_slick.append([x0, x1, y, lane])


func slick_at(feet: Vector2, lane: int) -> bool:
	for s: Array in _slick:
		if int(s[3]) == lane and feet.x >= float(s[0]) and feet.x <= float(s[1]) and absf(feet.y - float(s[2])) < 4.0:
			return true
	return false


func set_jammed(i: int, on: bool) -> void:
	if on:
		jammed[i] = true
	else:
		jammed.erase(i)


func is_jammed(i: int) -> bool:
	return jammed.has(i)


func door_count() -> int:
	return _doors.size()


## [x, y, lane a, lane b, half width] of door `i`.
func door(i: int) -> Array:
	return _doors[i]


## Door whose doorway contains `feet` in `lane`, or -1.
func door_at(feet: Vector2, lane: int) -> int:
	for i: int in _doors.size():
		var d: Array = _doors[i]
		if (d[2] == lane or d[3] == lane) and absf(feet.x - d[0]) <= d[4] and absf(feet.y - d[1]) <= 6.0:
			return i
	return -1


## Door `i`'s x range (left, right).
func door_span(i: int) -> Vector2:
	var d: Array = _doors[i]
	return Vector2(d[0] - d[4], d[0] + d[4])


## The lane on the other side of door `i` from `lane`.
func through(i: int, lane: int) -> int:
	var d: Array = _doors[i]
	return d[3] if d[2] == lane else d[2]


func floor_lanes() -> PackedInt32Array:
	return _floor_lanes


func stairs_lanes() -> PackedInt32Array:
	return _stairs_lanes


## Deepest lane used (0 when the house is one row of rooms).
func max_lane() -> int:
	var out: int = 0
	for l: int in _floor_lanes:
		out = maxi(out, l)
	return out


func floor_count() -> int:
	return _floors.size()


func stairs_count() -> int:
	return _stairs.size()


func wall_count() -> int:
	return _walls.size()


func floors() -> Array[PackedVector2Array]:
	return _floors


func stairs() -> Array[PackedVector2Array]:
	return _stairs


## The highest surface at `x` that is not above `min_y`, or null.
## Stairs count only where their height is at or below `stairs_min_y`.
func surface_at(x: float, min_y: float, stairs_min_y: float = INF, lane: int = 0) -> Hit:
	var best: Hit = null
	for i: int in _floors.size():
		if _floor_lanes[i] == lane:
			best = _better(best, _floors[i], x, min_y, false)
	if stairs_min_y < INF:
		for i: int in _stairs.size():
			if _stairs_lanes[i] != lane or (mover_query and closed_stairs.has(i)):
				continue
			var seg: PackedVector2Array = _stairs[i]
			var y: float = _y_on(seg, x)
			if not is_nan(y) and y >= stairs_min_y:
				best = _better(best, seg, x, min_y, true)
	return best


## Lower end of a staircase whose foot is within `radius` of `feet`, or null.
func stairs_foot_near(feet: Vector2, radius: float, lane: int = 0) -> Variant:
	for i: int in _stairs.size():
		if _stairs_lanes[i] != lane or (mover_query and closed_stairs.has(i)):
			continue
		var seg: PackedVector2Array = _stairs[i]
		var foot: Vector2 = seg[0] if seg[0].y > seg[1].y else seg[1]
		if feet.distance_to(foot) <= radius:
			return foot
	return null



## The top end of a flight within `radius` of `feet` (or null).
func stairs_top_near(feet: Vector2, radius: float, lane: int = 0) -> Variant:
	for i: int in _stairs.size():
		if _stairs_lanes[i] != lane:
			continue
		var seg: PackedVector2Array = _stairs[i]
		var top: Vector2 = seg[0] if seg[0].y < seg[1].y else seg[1]
		if feet.distance_to(top) <= radius:
			return top
	return null

## Returns `x` pushed out of every wall whose span contains `feet_y`.
## `prev_x` tells which side the body came from.
func clamp_x(prev_x: float, x: float, feet_y: float, margin: float, lane: int = 0) -> float:
	for i: int in _walls.size():
		var w: Vector3 = _walls[i]
		if _wall_lanes[i] != lane or feet_y < w.y or feet_y > w.z:
			continue
		if prev_x <= w.x:
			x = minf(x, w.x - margin)
		else:
			x = maxf(x, w.x + margin)
	return x


static func _add_segment(list: Array[PackedVector2Array], a: Vector2, b: Vector2) -> bool:
	if is_equal_approx(a.x, b.x):
		return false
	if a.x > b.x:
		var t: Vector2 = a
		a = b
		b = t
	list.append(PackedVector2Array([a, b]))
	return true


## Height of a segment at x, NAN outside it.
static func _y_on(seg: PackedVector2Array, x: float) -> float:
	var a: Vector2 = seg[0]
	var b: Vector2 = seg[1]
	if x < a.x or x > b.x:
		return NAN
	return lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))


static func _better(best: Hit, seg: PackedVector2Array, x: float, min_y: float, is_stairs: bool) -> Hit:
	var y: float = _y_on(seg, x)
	if is_nan(y) or y < min_y:
		return best
	# On a tie (where stairs meet a floor) the floor wins, so a mover walking
	# off the end of the stairs is back on the floor.
	if best == null or y < best.y - 0.001 or (absf(y - best.y) <= 0.001 and best.stairs and not is_stairs):
		return Hit.new(y, atan2(seg[1].y - seg[0].y, seg[1].x - seg[0].x), is_stairs)
	return best
