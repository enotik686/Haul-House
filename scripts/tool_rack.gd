class_name ToolRack
extends RefCounted
## The gear rack on the van. The crew loads tools into the van in the garage;
## in the house every tool is one physical copy hanging on a hook by the van.
## A mover walks up to a hook and presses grab to take the tool (at most
## `max_per_mover` at once) or to hang their own back. What a mover carries
## is its MoverState.tool (all its tools combined). Pure: no scene nodes.

## Tools on the hooks, in hook order.
var tools: Array[ToolData] = []
## Feet point in front of each hook.
var spots: PackedVector2Array = PackedVector2Array()
## Mover id holding each hook's tool, -1 = hanging on the rack.
var holders: PackedInt32Array = PackedInt32Array()
var max_per_mover: int = 4


## Hangs `list` on hooks spread evenly over [from_x, to_x] at floor height y.
func setup(list: Array[ToolData], from_x: float, to_x: float, y: float, p_max: int) -> void:
	tools = list.duplicate()
	max_per_mover = p_max
	spots.resize(tools.size())
	holders.resize(tools.size())
	holders.fill(-1)
	for i: int in tools.size():
		var k: float = (i + 1.0) / (tools.size() + 1.0)
		spots[i] = Vector2(lerpf(from_x, to_x, k), y)


## Nearest hook within `radius` of the feet point: one still hanging, or one
## whose tool `mover_id` holds (to hang it back). -1 if none.
func hook_near(pos: Vector2, radius: float, mover_id: int) -> int:
	var best: int = -1
	var best_d: float = radius
	for i: int in spots.size():
		if holders[i] >= 0 and holders[i] != mover_id:
			continue
		var d: float = spots[i].distance_to(pos)
		if d < best_d:
			best_d = d
			best = i
	return best


func count_of(mover_id: int) -> int:
	return holders.count(mover_id)


## Takes (hold = true) or hangs back (hold = false) the tool on `hook`.
## Idempotent, so a repeated network request changes nothing. Returns true if
## something changed.
func set_held(hook: int, mover_id: int, hold: bool) -> bool:
	if hook < 0 or hook >= holders.size():
		return false
	if hold:
		if holders[hook] != -1 or count_of(mover_id) >= max_per_mover:
			return false
		holders[hook] = mover_id
		return true
	if holders[hook] != mover_id:
		return false
	holders[hook] = -1
	return true


## A mover that left or fell out: its tools go back on the rack.
func drop_all(mover_id: int) -> void:
	for i: int in holders.size():
		if holders[i] == mover_id:
			holders[i] = -1


func tools_of(mover_id: int) -> Array[ToolData]:
	var out: Array[ToolData] = []
	for i: int in holders.size():
		if holders[i] == mover_id:
			out.append(tools[i])
	return out
