class_name NavGraph
extends RefCounted
## Path finding over a house's floors and stairs for AI bodies (monster, bot).
## Pure: built from WalkSurfaces. Vertices are segment ends (and stair ends
## lying on a floor); edges run along floors and stairs. A body asks for the
## next step towards a target and gets a walk direction plus whether to hold
## "climb" (step onto the stairs ahead).

## Points closer than this are one vertex; a point this close to a segment lies on it.
const MERGE: float = 2.0
## A body belongs to a segment when its feet are this close to it vertically.
const LOCATE_TOLERANCE: float = 16.0
## A body counts as standing at a vertex within this horizontal distance.
const ARRIVE: float = 4.0

var _verts: PackedVector2Array = PackedVector2Array()
## Per vertex: Array of [to_vertex: int, cost: float, stairs: bool].
var _adj: Array[Array] = []
## [a, b, stairs, vertex ids sorted by x]
var _segs: Array[Array] = []


func _init(surfaces: WalkSurfaces) -> void:
	for seg: PackedVector2Array in surfaces.floors():
		_segs.append([seg[0], seg[1], false, []])
	for seg: PackedVector2Array in surfaces.stairs():
		_segs.append([seg[0], seg[1], true, []])
	for s: Array in _segs:
		_vertex(s[0])
		_vertex(s[1])
	for v: int in _verts.size():
		_adj.append([])
	# Every vertex lying on a segment splits it; consecutive ones are linked.
	for s: Array in _segs:
		var on: Array = []
		for v: int in _verts.size():
			if _on_segment(s, _verts[v]):
				on.append(v)
		on.sort_custom(func(p: int, q: int) -> bool: return _verts[p].x < _verts[q].x)
		s[3] = on
		for i: int in on.size() - 1:
			var p: int = on[i]
			var q: int = on[i + 1]
			var cost: float = _verts[p].distance_to(_verts[q])
			_adj[p].append([q, cost, s[2]])
			_adj[q].append([p, cost, s[2]])


func vertex_count() -> int:
	return _verts.size()


## Next move from `from` towards `to` (feet points; the flags say whether each
## body is on stairs). Returns {"dir": -1/0/1, "climb": bool, "distance": float}.
## distance is INF when the target is unreachable.
func next_step(from: Vector2, from_stairs: bool, to: Vector2, to_stairs: bool) -> Dictionary:
	var sf: int = _locate(from, from_stairs)
	var st: int = _locate(to, to_stairs)
	if sf < 0 or st < 0:
		return {"dir": 0, "climb": false, "distance": INF}
	if sf == st:
		var dx: float = to.x - from.x
		return {"dir": 0 if absf(dx) < ARRIVE else signi(roundi(signf(dx))), "climb": false, "distance": from.distance_to(to)}
	var path: Dictionary = _path(from, sf, to, st)
	var nodes: Array = path["nodes"]
	if nodes.is_empty():
		return {"dir": 0, "climb": false, "distance": INF}
	# nodes: vertex ids from the first waypoint on; -1 marks the target itself.
	# Standing at the first waypoint already: aim at the next one.
	var k: int = 0
	if nodes.size() > 1 and absf(_verts[nodes[0]].x - from.x) < ARRIVE:
		k = 1
	var wp: Vector2 = _point(nodes[k], to)
	# Hold "climb" while at or approaching a vertex whose next edge is stairs.
	var climb: bool = false
	if k == 1:
		climb = _is_stairs_edge(nodes[0], nodes[1])
	elif nodes.size() > 1:
		climb = _is_stairs_edge(nodes[0], nodes[1]) and _verts[nodes[0]].distance_to(from) < 48.0
	var d: float = wp.x - from.x
	var dir: int = 0 if absf(d) < 0.5 else (1 if d > 0.0 else -1)
	return {"dir": dir, "climb": climb, "distance": path["cost"]}


## Path length between two feet points, INF if unreachable.
func distance(from: Vector2, from_stairs: bool, to: Vector2, to_stairs: bool) -> float:
	return next_step(from, from_stairs, to, to_stairs)["distance"]


func _vertex(p: Vector2) -> int:
	for i: int in _verts.size():
		if _verts[i].distance_to(p) <= MERGE:
			return i
	_verts.append(p)
	return _verts.size() - 1


func _on_segment(s: Array, p: Vector2) -> bool:
	var a: Vector2 = s[0]
	var b: Vector2 = s[1]
	if p.x < a.x - MERGE or p.x > b.x + MERGE:
		return false
	var t: float = clampf((p.x - a.x) / (b.x - a.x), 0.0, 1.0)
	return absf(lerpf(a.y, b.y, t) - p.y) <= MERGE


## Segment a body stands on, -1 if none.
func _locate(p: Vector2, stairs: bool) -> int:
	var best: int = -1
	var best_d: float = LOCATE_TOLERANCE
	for i: int in _segs.size():
		var s: Array = _segs[i]
		if s[2] != stairs:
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


func _is_stairs_edge(p: int, q: int) -> bool:
	if p < 0 or q < 0:
		return false
	for e: Array in _adj[p]:
		if e[0] == q:
			return e[2]
	return false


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
