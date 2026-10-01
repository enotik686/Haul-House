class_name NavGraph
extends RefCounted
## Path finding over a house's floors, stairs and doorways for AI bodies
## (monster, bot). Pure: built from WalkSurfaces. Vertices are segment ends,
## stair ends lying on a floor and doorway points (one per lane); edges run
## along floors and stairs, and through doorways between lanes. A body asks for
## the next step towards a target and gets a walk direction, whether to hold
## "climb" (step onto the stairs ahead) and `depth` (+1 / -1: step deeper in /
## back out through the doorway it stands in).

## Points closer than this are one vertex; a point this close to a segment lies on it.
const MERGE: float = 2.0
## A body belongs to a segment when its feet are this close to it vertically.
const LOCATE_TOLERANCE: float = 16.0
## A body counts as standing at a vertex within this horizontal distance.
const ARRIVE: float = 4.0
## Walking cost of stepping through a doorway.
const DOOR_COST: float = 40.0

enum Edge { WALK, STAIRS, DOOR }

var _verts: PackedVector2Array = PackedVector2Array()
var _vlanes: PackedInt32Array = PackedInt32Array()
## Per vertex: Array of [to_vertex: int, cost: float, kind: Edge].
var _adj: Array[Array] = []
## [a, b, stairs, vertex ids sorted by x, lane]
var _segs: Array[Array] = []


func _init(surfaces: WalkSurfaces) -> void:
	var fl: PackedInt32Array = surfaces.floor_lanes()
	var sl: PackedInt32Array = surfaces.stairs_lanes()
	var floors: Array[PackedVector2Array] = surfaces.floors()
	var stairs: Array[PackedVector2Array] = surfaces.stairs()
	for i: int in floors.size():
		_segs.append([floors[i][0], floors[i][1], false, [], fl[i]])
	for i: int in stairs.size():
		_segs.append([stairs[i][0], stairs[i][1], true, [], sl[i]])
	for s: Array in _segs:
		_vertex(s[0], s[4])
		_vertex(s[1], s[4])
	# A doorway is a vertex on the floor of each of its two lanes.
	var door_pairs: Array[Vector2i] = []
	for i: int in surfaces.door_count():
		var d: Array = surfaces.door(i)
		var p := Vector2(d[0], d[1])
		door_pairs.append(Vector2i(_vertex(p, d[2]), _vertex(p, d[3])))
	for v: int in _verts.size():
		_adj.append([])
	# Every vertex lying on a segment splits it; consecutive ones are linked.
	for s: Array in _segs:
		var on: Array = []
		for v: int in _verts.size():
			if _vlanes[v] == s[4] and _on_segment(s, _verts[v]):
				on.append(v)
		on.sort_custom(func(p: int, q: int) -> bool: return _verts[p].x < _verts[q].x)
		s[3] = on
		for i: int in on.size() - 1:
			var p: int = on[i]
			var q: int = on[i + 1]
			var cost: float = _verts[p].distance_to(_verts[q])
			var kind: Edge = Edge.STAIRS if s[2] else Edge.WALK
			_adj[p].append([q, cost, kind])
			_adj[q].append([p, cost, kind])
	for pair: Vector2i in door_pairs:
		_adj[pair.x].append([pair.y, DOOR_COST, Edge.DOOR])
		_adj[pair.y].append([pair.x, DOOR_COST, Edge.DOOR])


func vertex_count() -> int:
	return _verts.size()


## Next move from `from` towards `to` (feet points; the flags say whether each
## body is on stairs, the lanes where they are). Returns {"dir": -1/0/1,
## "climb": bool, "depth": -1/0/1, "distance": float}; distance is INF when
## the target is unreachable.
func next_step(from: Vector2, from_stairs: bool, to: Vector2, to_stairs: bool, from_lane: int = 0, to_lane: int = 0) -> Dictionary:
	var none: Dictionary = {"dir": 0, "climb": false, "depth": 0, "distance": INF}
	var sf: int = _locate(from, from_stairs, from_lane)
	var st: int = _locate(to, to_stairs, to_lane)
	if sf < 0 or st < 0:
		return none
	if sf == st:
		var dx: float = to.x - from.x
		return {"dir": 0 if absf(dx) < ARRIVE else signi(roundi(signf(dx))), "climb": false, "depth": 0, "distance": from.distance_to(to)}
	var path: Dictionary = _path(from, sf, to, st)
	var nodes: Array = path["nodes"]
	if nodes.is_empty():
		return none
	# nodes: vertex ids from the first waypoint on; -1 marks the target itself.
	# Standing at the first waypoint already: aim at the next one.
	var k: int = 0
	if nodes.size() > 1 and nodes[0] >= 0 and absf(_verts[nodes[0]].x - from.x) < ARRIVE and _vlanes[nodes[0]] == from_lane:
		k = 1
	# Still on a flight at its foot (or top) with a floor edge next: step off
	# the stairs first, a bit past the vertex, or walking on would climb back.
	var stepping_off: bool = from_stairs and nodes.size() > 1 and nodes[0] >= 0 and _edge_kind(nodes[0], nodes[1]) != Edge.STAIRS
	if stepping_off:
		k = 0
	# Standing in a doorway whose edge is next: step through it.
	if k == 1 and _edge_kind(nodes[0], nodes[1]) == Edge.DOOR:
		return {"dir": 0, "climb": false, "depth": signi(_vlanes[nodes[1]] - _vlanes[nodes[0]]), "distance": path["cost"]}
	var wp: Vector2 = _point(nodes[k], to)
	# Hold "climb" while at or approaching a vertex whose next edge is stairs.
	var climb: bool = false
	# (The last leg to a target standing on a flight is a stairs leg too: from
	# its foot "climb" must be held, or a monster dithers at the foot.)
	var next_stairs: bool = nodes.size() > 1 and ((nodes[1] < 0 and to_stairs) or (nodes[1] >= 0 and _edge_kind(nodes[0], nodes[1]) == Edge.STAIRS))
	if k == 1:
		climb = next_stairs
	elif nodes.size() > 1:
		climb = next_stairs and _verts[nodes[0]].distance_to(from) < 48.0
	var d: float = wp.x - from.x
	if stepping_off and k == 0:
		d += signf(d) * 8.0 if absf(d) > 0.01 else 0.0
	var dir: int = 0 if absf(d) < 0.5 else (1 if d > 0.0 else -1)
	return {"dir": dir, "climb": climb, "depth": 0, "distance": path["cost"]}


## Path length between two feet points, INF if unreachable.
func distance(from: Vector2, from_stairs: bool, to: Vector2, to_stairs: bool, from_lane: int = 0, to_lane: int = 0) -> float:
	return next_step(from, from_stairs, to, to_stairs, from_lane, to_lane)["distance"]


func _vertex(p: Vector2, lane: int) -> int:
	for i: int in _verts.size():
		if _vlanes[i] == lane and _verts[i].distance_to(p) <= MERGE:
			return i
	_verts.append(p)
	_vlanes.append(lane)
	return _verts.size() - 1


func _on_segment(s: Array, p: Vector2) -> bool:
	var a: Vector2 = s[0]
	var b: Vector2 = s[1]
	if p.x < a.x - MERGE or p.x > b.x + MERGE:
		return false
	var t: float = clampf((p.x - a.x) / (b.x - a.x), 0.0, 1.0)
	return absf(lerpf(a.y, b.y, t) - p.y) <= MERGE


## Segment a body stands on, -1 if none.
func _locate(p: Vector2, stairs: bool, lane: int) -> int:
	var best: int = -1
	var best_d: float = LOCATE_TOLERANCE
	for i: int in _segs.size():
		var s: Array = _segs[i]
		if s[2] != stairs or s[4] != lane:
			continue
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		if p.x < a.x - 1.0 or p.x > b.x + 1.0:
			continue
		var y: float = lerpf(a.y, b.y, clampf((p.x - a.x) / (b.x - a.x), 0.0, 1.0))
		var d: float = absf(y - p.y)
		if d <= best_d:
			best_d = d
			best = i
	return best


## Neighbors of a free point on segment `si`: nearest vertex on each side.
func _entry(p: Vector2, si: int) -> Array:
	var on: Array = _segs[si][3]
	var left: int = -1
	var right: int = -1
	for v: int in on:
		if _verts[v].x <= p.x:
			left = v
		elif right < 0:
			right = v
	var out: Array = []
	if left >= 0:
		out.append(left)
	if right >= 0:
		out.append(right)
	return out


func _edge_kind(p: int, q: int) -> Edge:
	if p < 0 or q < 0:
		return Edge.WALK
	for e: Array in _adj[p]:
		if e[0] == q:
			return e[2]
	return Edge.WALK


func _point(node: int, target: Vector2) -> Vector2:
	return target if node < 0 else _verts[node]


## Dijkstra from a free point to a free point. Returns {"nodes": [...], "cost"}
## where nodes lists the vertices to walk through, ending with -1 (the target).
func _path(from: Vector2, sf: int, to: Vector2, st: int) -> Dictionary:
	var n: int = _verts.size()
	var dist: PackedFloat32Array = PackedFloat32Array()
	var prev: PackedInt32Array = PackedInt32Array()
	var done: PackedByteArray = PackedByteArray()
	dist.resize(n)
	prev.resize(n)
	done.resize(n)
	for i: int in n:
		dist[i] = INF
		prev[i] = -1
	for v: int in _entry(from, sf):
		dist[v] = from.distance_to(_verts[v])
	var exits: Array = _entry(to, st)
	while true:
		var u: int = -1
		for i: int in n:
			if done[i] == 0 and dist[i] < INF and (u < 0 or dist[i] < dist[u]):
				u = i
		if u < 0:
			break
		done[u] = 1
		for e: Array in _adj[u]:
			var v: int = e[0]
			var nd: float = dist[u] + e[1]
			if nd < dist[v]:
				dist[v] = nd
				prev[v] = u
	var best_exit: int = -1
	var best_cost: float = INF
	for v: int in exits:
		var c: float = dist[v] + _verts[v].distance_to(to)
		if c < best_cost:
			best_cost = c
			best_exit = v
	if best_exit < 0:
		return {"nodes": [], "cost": INF}
	var nodes: Array = [-1]
	var cur: int = best_exit
	while cur >= 0:
		nodes.push_front(cur)
		cur = prev[cur]
	return {"nodes": nodes, "cost": best_cost}
