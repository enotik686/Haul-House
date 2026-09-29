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


func add_floor(a: Vector2, b: Vector2) -> void:
	_add_segment(_floors, a, b)


func add_stairs(a: Vector2, b: Vector2) -> void:
	_add_segment(_stairs, a, b)


func add_wall(x: float, y_top: float, y_bottom: float) -> void:
	_walls.append(Vector3(x, minf(y_top, y_bottom), maxf(y_top, y_bottom)))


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
func surface_at(x: float, min_y: float, stairs_min_y: float = INF) -> Hit:
	var best: Hit = null
	for seg: PackedVector2Array in _floors:
		best = _better(best, seg, x, min_y, false)
	if stairs_min_y < INF:
		for seg: PackedVector2Array in _stairs:
			var y: float = _y_on(seg, x)
			if not is_nan(y) and y >= stairs_min_y:
				best = _better(best, seg, x, min_y, true)
	return best


## Lower end of a staircase whose foot is within `radius` of `feet`, or null.
func stairs_foot_near(feet: Vector2, radius: float) -> Variant:
	for seg: PackedVector2Array in _stairs:
		var foot: Vector2 = seg[0] if seg[0].y > seg[1].y else seg[1]
		if feet.distance_to(foot) <= radius:
			return foot
	return null


## Returns `x` pushed out of every wall whose span contains `feet_y`.
## `prev_x` tells which side the body came from.
func clamp_x(prev_x: float, x: float, feet_y: float, margin: float) -> float:
	for w: Vector3 in _walls:
		if feet_y < w.y or feet_y > w.z:
			continue
		if prev_x <= w.x:
			x = minf(x, w.x - margin)
		else:
			x = maxf(x, w.x + margin)
	return x


static func _add_segment(list: Array[PackedVector2Array], a: Vector2, b: Vector2) -> void:
	if is_equal_approx(a.x, b.x):
		return
	if a.x > b.x:
		var t: Vector2 = a
		a = b
		b = t
	list.append(PackedVector2Array([a, b]))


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
