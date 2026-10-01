class_name CarrySim
extends RefCounted
## Pure simulation of movers carrying furniture: walking on floors and stairs,
## grabbing grips, the rigid-bar pose between hands, tension, dragging, free
## fall, impacts and delivery to the van. No scene nodes: House feeds it input
## and turns `events` into EventBus signals and sounds; tests drive it headless.
##
## Units: house pixels and seconds, y grows down. All numbers come from
## GameBalance and ItemData.

var balance: GameBalance
var surfaces: WalkSurfaces
var movers: Array[MoverState] = []
var items: Array[ItemState] = []
## An item whose center enters this rect is loaded into the van.
var delivery_zone: Rect2 = Rect2()
## The van stands outside the front row of rooms.
var delivery_lane: int = 0
## Steps simulated so far (orders lane changes, see MoverState.lane_stamp).
var tick: int = 0
## Where a body that fell out of the world reappears (feet point).
var respawn_point: Vector2 = Vector2.ZERO
## Bodies below this y are respawned.
var fall_limit_y: float = 1000.0
var money: int = 0
## What happened during the last step(), for the scene layer. Each event is a
## Dictionary with "type" plus fields:
##   noise: amount, position, loud, kind, lane   grab / release: item, mover, grip
##   thud: position, speed              scrape: position
##   damage: item, amount, integrity    grip_broken: item, position
##   delivered: item, value          corner_drop: item, mover, position
##   door: mover, position, lane     (stepped through a doorway)
##   spill: item, position              chime: item, position
##   grab_request: mover, hold  (only without authority: ask the host to grab
##                  (hold = true) or release (hold = false); repeats are harmless)
##   gear: mover, hook, hold    (took / hung back a tool on the van rack)
##   gear_request: mover, hook, hold  (without authority, like grab_request)
var events: Array[Dictionary] = []
## Network authority. The host (and solo) owns items, noise, damage and
## delivery. A client sim (authority = false) only moves its own movers and
## poses the items they hold; everything else comes from host snapshots, and
## grab/release become `grab_request` events for the host.
var authority: bool = true
## Random timing of item specials (clock chimes). Seed it for repeatable tests.
var rng := RandomNumberGenerator.new()
## Gear rack on the van (null = no gear in this shift).
var rack: ToolRack
## Hiding spots (HouseLayout.hide_spots): {x, y, lane, kind, uses (entry
## times)}; MoverState.hide indexes them.
var hides: Array[Dictionary] = []
## Seconds simulated so far (hiding spot reuse).
var clock: float = 0.0
## Every delivery is worth this much more (the night's pay, NightData).
var pay_mul: float = 1.0
## Walk speed share while the power is out (PowerGrid.walk_mul; 1 = lights on).
var dark_walk_mul: float = 1.0


func _init(p_balance: GameBalance, p_surfaces: WalkSurfaces) -> void:
	balance = p_balance
	surfaces = p_surfaces


func add_mover(feet: Vector2) -> MoverState:
	var m := MoverState.new()
	m.id = movers.size()
	m.pos = feet
	m.prev_x = feet.x
	movers.append(m)
	return m


## `floor_point` is where the bottom center of the item rests.
func add_item(data: ItemData, floor_point: Vector2) -> ItemState:
	var it := ItemState.new()
	it.id = items.size()
	it.data = data
	it.base = floor_point
	_layout_free(it)
	it.attached = data.unhook_time
	it.home = floor_point
	if data.chime_noise > 0.0:
		it.chime_timer = rng.randf_range(data.chime_interval_min, data.chime_interval_max)
	items.append(it)
	return it


func step(dt: float) -> void:
	events.clear()
	tick += 1
	clock += dt
	# Nobody hides forever (the host decides, for every mover).
	if authority:
		for m: MoverState in movers:
			if m.hide >= 0:
				m.hide_time += dt
				if m.hide_time >= balance.hide_max_seconds:
					leave_hide(m, true)
	for m: MoverState in movers:
		if m.simulated:
			_step_mover(m, dt)
		else:
			# Remote movers are moved by the network; the host still hears their
			# steps and jumps.
			_remote_jump_noise(m)
			_step_noise(m, dt)
	_separate_bodies()
	_step_health(dt)
	for it: ItemState in items:
		if it.delivered:
			continue
		_carry_depth(it)
		_stairs_flag(it)
		if not authority and not held_locally(it):
			continue
		if it.is_held():
			_pose_held(it, dt)
		else:
			_step_free(it, dt)
		if authority:
			_item_specials(it, dt)
		if authority and not it.delivered and not it.decoy and it.lane == delivery_lane and delivery_zone.has_point(it.center):
			_deliver(it)


## ItemState.on_stairs for the view: a held item is on the stairs when one of
## its holders is; a free one when it rests on a flight.
func _stairs_flag(it: ItemState) -> void:
	if it.is_held():
		it.on_stairs = false
		for h: int in it.holders:
			if h >= 0 and h < movers.size() and movers[h].on_stairs:
				it.on_stairs = true
		return
	var s: WalkSurfaces.Hit = surfaces.surface_at(it.base.x, it.base.y - 2.0, it.base.y - 2.0, it.lane)
	it.on_stairs = it.grounded and s != null and s.stairs and absf(s.y - it.base.y) < 6.0


## A carried item goes as deep into the room as its holders.
func _carry_depth(it: ItemState) -> void:
	var sum: float = 0.0
	var n: int = 0
	for h: int in it.holders:
		if h >= 0 and h < movers.size():
			sum += movers[h].depth
			n += 1
	if n > 0:
		it.depth = sum / n


func all_delivered() -> bool:
	for it: ItemState in items:
		if not it.delivered and not it.data.bonus:
			return false
	return true


## Items that count as cargo (not false loot).
func cargo_count() -> int:
	var n: int = 0
	for it: ItemState in items:
		if not it.decoy:
			n += 1
	return n


func delivered_count() -> int:
	var n: int = 0
	for it: ItemState in items:
		if it.delivered and not it.decoy:
			n += 1
	return n


# --- grips ---------------------------------------------------------------


## World position of grip `idx`. 1-grip items are held by their center;
## 2-grip items by points near both ends, a bit below the top edge.
func grip_pos(it: ItemState, idx: int) -> Vector2:
	if it.data.grips == 1:
		return it.center
	var side: float = -1.0 if idx == 0 else 1.0
	var along: float = it.data.length * balance.grip_spacing_ratio * 0.5
	var inset: float = it.data.height * 0.5 - balance.grip_inset
	return it.center - ItemState.up_vec(it.angle) * inset + Vector2(cos(it.angle), sin(it.angle)) * side * along


func hand(m: MoverState) -> Vector2:
	return m.pos + Vector2(balance.hand_offset.x * m.face, balance.hand_offset.y)


## Nearest free grip within `radius` of the mover's reach point.
## Returns Vector2i(item index, grip index) or (-1, -1).
func nearest_free_grip(m: MoverState, radius: float) -> Vector2i:
	var reach: Vector2 = m.pos + Vector2(0.0, -balance.reach_height)
	var best := Vector2i(-1, -1)
	var best_d: float = radius
	for it: ItemState in items:
		if it.delivered or it.lane != m.lane:
			continue
		for i: int in it.data.grips:
			if it.holders[i] >= 0:
				continue
			var d: float = grip_pos(it, i).distance_to(reach)
			if d < best_d:
				best_d = d
				best = Vector2i(it.id, i)
	return best


func try_grab(m: MoverState) -> bool:
	if m.item != null or m.stun > 0.0:
		return false
	var found: Vector2i = nearest_free_grip(m, balance.grab_radius)
	if found.x < 0:
		# Nothing to hold here: the scene tells monsters (a mimic may be it).
		events.append({"type": &"grab_miss", "mover": m.id, "position": hand(m)})
		return false
	var it: ItemState = items[found.x]
	# False loot (FalseLoot): the fake gives itself away and is gone.
	if it.decoy:
		events.append({"type": &"decoy_grab", "item": it.id, "mover": m.id, "position": it.center})
		return false
	var i: int = found.y
	# Fixed in place (a chandelier): the grab starts unhooking it instead.
	if it.attached > 0.0:
		if it.unhooker < 0:
			it.unhooker = m.id
			events.append({"type": &"unhook", "item": it.id, "mover": m.id, "position": it.center})
		return false
	# Grabbing one end of a lying 2-grip item: the other end starts as a free,
	# dragged end at its current spot.
	if it.data.grips == 2 and it.holders[1 - i] < 0:
		it.free_end = grip_pos(it, 1 - i)
		it.free_end_vy = 0.0
	it.holders[i] = m.id
	m.item = it
	m.grip = i
	it.lane = m.lane
	it.grounded = false
	it.vel = Vector2.ZERO
	events.append({"type": &"grab", "item": it.id, "mover": m.id, "grip": i})
	return true


## Host side of a client's grab_request. Explicit and idempotent: a request
## repeated while the answer is still on its way changes nothing.
func request_grab(m: MoverState, hold: bool) -> void:
	if m.stun > 0.0:
		return
	if hold and m.item == null:
		try_grab(m)
	elif not hold and m.item != null:
		release(m)


## Host side of taking / hanging back a tool (idempotent, see ToolRack).
func request_gear(m: MoverState, hook: int, hold: bool) -> void:
	if rack == null or m.stun > 0.0:
		return
	if rack.set_held(hook, m.id, hold):
		apply_gear(m)
		events.append({"type": &"gear", "mover": m.id, "hook": hook, "hold": hold})


## A mate showing "Подсадить" (MoverState.BOOST_EMOTE) right by `m`, on their
## feet in the same row: `m` jumps off their hands (-1 = none).
func boost_helper(m: MoverState) -> int:
	for o: MoverState in movers:
		if o == m or o.emote != MoverState.BOOST_EMOTE or not o.present or o.down or o.item != null or not o.grounded:
			continue
		if o.lane == m.lane and absf(o.pos.x - m.pos.x) <= balance.boost_radius and absf(o.pos.y - m.pos.y) < 30.0 \
				and absf(o.depth - m.depth) < 0.35:
			return o.id
	return -1


## A standing mate close enough to hand a tool to (-1 = none): same row, on
## their feet, room for one more tool.
func give_target(m: MoverState) -> int:
	if rack == null or rack.count_of(m.id) == 0:
		return -1
	for o: MoverState in movers:
		if o == m or not o.present or o.down or o.hidden or o.lane != m.lane:
			continue
		if rack.count_of(o.id) >= rack.max_per_mover:
			continue
		if absf(o.pos.x - m.pos.x) <= balance.give_tool_radius and absf(o.pos.y - m.pos.y) < 50.0:
			return o.id
	return -1


## Host: `m` hands the tool it took last to `to` (hand to hand, no trip to
## the van). Returns true if a tool changed hands.
func give_tool(m: MoverState, to: MoverState) -> bool:
	if rack == null or m == to or m.down or to.down or not to.present or rack.count_of(to.id) >= rack.max_per_mover:
		return false
	if absf(to.pos.x - m.pos.x) > balance.give_tool_radius + 20.0 or to.lane != m.lane:
		return false
	for i: int in range(rack.holders.size() - 1, -1, -1):
		if rack.holders[i] == m.id:
			rack.holders[i] = to.id
			apply_gear(m)
			apply_gear(to)
			events.append({"type": &"tool_given", "mover": m.id, "target": to.id, "hook": i, "position": to.pos})
			return true
	return false


## A mover's tool = everything it took from the rack, combined.
func apply_gear(m: MoverState) -> void:
	if rack != null:
		m.tool = ToolData.combine(rack.tools_of(m.id))


func release(m: MoverState) -> void:
	var it: ItemState = m.item
	if it == null:
		return
	var idx: int = m.grip
	# The other holder keeps the item; the released end becomes the dragged end.
	if it.data.grips == 2 and it.holders[1 - idx] >= 0:
		m.abandons += 1
		it.free_end = grip_pos(it, idx)
		it.free_end_vy = 0.0
	it.holders[idx] = -1
	m.item = null
	m.grip = -1
	it.last_holder = m.id
	if not it.is_held():
		var up: Vector2 = ItemState.up_vec(it.angle)
		it.base = it.center - up * it.data.height * 0.5
		it.vel = Vector2(m.vel.x, minf(0.0, m.vel.y)) * balance.release_velocity_keep
		# A pass: a light thing let go at a run flies on in an arc; a mate can
		# catch it with E in the air (else it lands hard).
		if it.data.grips == 1 and absf(m.vel.x) >= balance.toss_min_speed:
			it.vel = Vector2(signf(m.vel.x) * balance.toss_speed, -balance.toss_lift)
			events.append({"type": &"tossed", "item": it.id, "mover": m.id, "position": it.center})
		it.grounded = false
		# Let go at a throw window: out it goes, thrown into the yard; with a rope
		# it goes down slowly instead.
		var wx: float = surfaces.window_near(m.pos, m.lane, balance.window_radius)
		if not is_nan(wx):
			var out_dir: float = -1.0 if m.pos.x >= wx else 1.0
			if m.tool == null or not m.tool.rope:
				# Over the sill: it leaves the house at once and flies on.
				it.base.x = wx + out_dir * (it.data.length * 0.5 + 6.0)
				it.vel = Vector2(out_dir * balance.window_throw_speed, -balance.window_throw_lift)
				events.append({"type": &"thrown", "item": it.id, "position": it.base})
			else:
				it.base.x = wx + out_dir * (it.data.length * 0.5 + 6.0)
				it.vel = Vector2.ZERO
				it.roped = true
				events.append({"type": &"rope", "item": it.id, "position": it.base})
	events.append({"type": &"release", "item": it.id, "mover": m.id, "grip": idx})


# --- hiding (Phase 15A.3a) --------------------------------------------------


## The free hiding spot a mover stands at (-1 = none): same row and floor,
## within hide_radius, nobody else in it.
func hide_near(m: MoverState) -> int:
	if m.on_stairs or not m.grounded:
		return -1
	for i: int in hides.size():
		var h: Dictionary = hides[i]
		if int(h["lane"]) != m.lane or absf(m.pos.y - float(h["y"])) > 30.0 or absf(m.pos.x - float(h["x"])) > balance.hide_radius:
			continue
		if _hide_taken(i, m):
			continue
		return i
	return -1


func _hide_taken(i: int, by: MoverState) -> bool:
	for o: MoverState in movers:
		if o != by and o.hide == i:
			return true
	return false


## Host: gets a mover into spot `i` if they may (hands free, on their feet,
## there, free). Getting in is heard: louder at a run and in a spot used lately.
func enter_hide(m: MoverState, i: int) -> bool:
	if i < 0 or i >= hides.size() or m.hide >= 0 or m.item != null or m.stun > 0.0 or not m.present:
		return false
	var h: Dictionary = hides[i]
	if int(h["lane"]) != m.lane or absf(m.pos.x - float(h["x"])) > balance.hide_radius + 10.0 or absf(m.pos.y - float(h["y"])) > 30.0 or _hide_taken(i, m):
		return false
	var uses: Array = h.get_or_add("uses", [])
	var recent: int = 0
	for t: float in uses:
		if clock - t < balance.hide_repeat_window:
			recent += 1
	uses.append(clock)
	var run: float = clampf(absf(m.vel.x) / balance.base_walk_speed, 0.0, 1.0)
	m.hide = i
	m.hides_used += 1
	m.hide_time = 0.0
	m.vel = Vector2.ZERO
	m.vdepth = 0.0
	m.pos.x = float(h["x"])
	_noise(balance.hide_noise * (1.0 + run) * (1.0 + balance.hide_repeat_mul * recent), m.pos, true, &"hide", m)
	events.append({"type": &"hide", "mover": m.id, "spot": i, "position": m.pos})
	return true


## Host: out of the hiding spot (`burst`: held out too long, loud).
func leave_hide(m: MoverState, burst: bool = false) -> void:
	if m.hide < 0:
		return
	var i: int = m.hide
	m.hide = -1
	m.hide_time = 0.0
	m.depth = minf(m.depth, 0.3)
	_noise(balance.hide_burst_noise if burst else balance.hide_exit_noise, m.pos, true, &"hide", m)
	events.append({"type": &"unhide", "mover": m.id, "spot": i, "position": m.pos, "burst": burst})


## Host side of a client's hide_request (idempotent: spot -1 = get out).
func request_hide(m: MoverState, spot: int) -> void:
	if spot < 0:
		leave_hide(m)
	elif m.hide < 0:
		enter_hide(m, spot)


## A hidden mover stays put, deep in the spot; E gets out.
func _step_hidden(m: MoverState, pressed: bool) -> void:
	m.vel = Vector2.ZERO
	m.vdepth = 0.0
	if m.hide < hides.size():
		m.pos.x = float(hides[m.hide]["x"])
	m.depth = 0.85 if hides.is_empty() or hides[mini(m.hide, hides.size() - 1)]["kind"] == &"wardrobe" else 0.2
	if pressed:
		if authority:
			leave_hide(m)
		else:
			events.append({"type": &"hide_request", "mover": m.id, "spot": -1})


# --- bodies ------------------------------------------------------------------

## Px per MoverState.depth unit (a depth step measured like a step along x).
const DEPTH_PX: float = HouseLayout.DEPTH_UNIT_M / HouseLayout.M_PER_PX


## Movers are solid to each other: two bodies closer than 2 x body_radius on
## the floor plane (x and depth) are pushed apart, half each (all of it onto
## the one this machine moves when the other is remote). Walls and furniture
## still win: a push into them is undone.
func _separate_bodies() -> void:
	var r: float = balance.body_radius
	if r <= 0.0:
		return
	for i: int in movers.size():
		var a: MoverState = movers[i]
		if not _solid(a):
			continue
		for j: int in range(i + 1, movers.size()):
			var b: MoverState = movers[j]
			if not _solid(b) or a.lane != b.lane or absf(a.pos.y - b.pos.y) > 30.0:
				continue
			if a.item != null and a.item == b.item:
				continue
			var d := Vector2(b.pos.x - a.pos.x, (b.depth - a.depth) * DEPTH_PX)
			var dist: float = d.length()
			if dist >= 2.0 * r:
				continue
			if dist < 0.01:
				d = Vector2(1.0 if a.id < b.id else -1.0, 0.0)
				dist = 1.0
			# Head-on (same depth): step aside in depth, so one walks round the
			# other instead of the two pushing like walls (Bob going for the far end).
			if absf(d.y) < r * 0.5:
				d.y = (r * 0.6 if a.depth <= b.depth and a.id < b.id else -r * 0.6) if absf(d.y) < 0.01 else signf(d.y) * r * 0.6
				dist = d.length()
			var push: Vector2 = d / dist * (2.0 * r - dist)
			var share_a: float = 0.5 if a.simulated and b.simulated else (1.0 if a.simulated else 0.0)
			var share_b: float = 1.0 - share_a if a.simulated or b.simulated else 0.0
			_nudge(a, -push * share_a)
			_nudge(b, push * share_b)


func _solid(m: MoverState) -> bool:
	return m.present and not m.down and not m.hidden and m.dragged_by < 0 and not m.on_stairs \
			and m.depth <= balance.depth_free_max + 0.01


func _nudge(m: MoverState, by: Vector2) -> void:
	if by == Vector2.ZERO or not m.simulated:
		return
	var x: float = surfaces.clamp_x(m.pos.x, m.pos.x + by.x, m.pos.y, balance.body_margin, m.lane)
	if not surfaces.blocked(x, m.depth, m.pos.y, m.lane) or surfaces.blocked(m.pos.x, m.depth, m.pos.y, m.lane):
		m.pos.x = x
	var depth: float = clampf(m.depth + by.y / DEPTH_PX, balance.depth_min, balance.depth_free_max)
	if not surfaces.blocked(m.pos.x, depth, m.pos.y, m.lane):
		m.depth = depth


# --- health, down and dragging (owner request 2026-09-30) -------------------


## Host: takes health; at 0 the mover goes down.
func hurt(m: MoverState, amount: float) -> void:
	if not authority or m.down or amount <= 0.0 or not m.present:
		return
	m.hp = maxf(0.0, m.hp - amount)
	events.append({"type": &"hurt", "mover": m.id, "amount": amount, "hp": m.hp, "position": m.pos})
	if m.hp <= 0.0:
		_knock_down(m)


func _knock_down(m: MoverState) -> void:
	m.down = true
	m.hp = 0.0
	m.stun = 0.0
	if m.item != null:
		release(m)
	if m.dragging >= 0:
		stop_drag(m)
	if m.hide >= 0:
		leave_hide(m)
	_noise(balance.down_noise, m.pos, true, &"bump", m)
	events.append({"type": &"downed", "mover": m.id, "position": m.pos})


## A downed mover within drag reach of `m` nobody drags yet (-1 = none).
func downed_near(m: MoverState) -> int:
	for o: MoverState in movers:
		if o != m and o.down and o.present and o.dragged_by < 0 and o.lane == m.lane \
				and absf(o.pos.x - m.pos.x) <= balance.drag_reach and absf(o.pos.y - m.pos.y) < 50.0:
			return o.id
	return -1


## Host: `m` takes a downed mate by the collar (hands must be free).
func start_drag(m: MoverState, body: MoverState) -> bool:
	if m.down or m.item != null or m.dragging >= 0 or m.stun > 0.0 or not body.down or body.dragged_by >= 0 or body.lane != m.lane:
		return false
	if absf(body.pos.x - m.pos.x) > balance.drag_reach + 10.0:
		return false
	m.dragging = body.id
	body.dragged_by = m.id
	events.append({"type": &"drag", "mover": m.id, "target": body.id, "position": body.pos})
	return true


func stop_drag(m: MoverState) -> void:
	if m.dragging < 0:
		return
	var body: MoverState = movers[m.dragging]
	body.dragged_by = -1
	m.dragging = -1
	events.append({"type": &"drag_end", "mover": m.id, "target": body.id, "position": body.pos})


## Host side of a client's drag_request (target -1 = let go).
func request_drag(m: MoverState, target: int) -> void:
	if target < 0:
		stop_drag(m)
	elif target < movers.size():
		start_drag(m, movers[target])


## Host: very slow healing; a downed body rides on its carrier's back (the
## view lifts it) and comes to in the van's drop zone.
func _step_health(dt: float) -> void:
	for m: MoverState in movers:
		if m.dragging >= 0:
			var body: MoverState = movers[m.dragging]
			if not body.down or not m.present or m.down:
				if authority:
					stop_drag(m)
				continue
			body.pos = m.pos
			body.prev_x = body.pos.x
			body.lane = m.lane
			body.depth = m.depth
			body.on_stairs = m.on_stairs
			body.grounded = m.grounded
			body.vel = m.vel
			if authority and absf(m.vel.x) > balance.drag_min_speed:
				_noise(balance.drag_body_noise_per_sec * dt, body.pos, false, &"drag", m)
			if authority and body.lane == delivery_lane and delivery_zone.has_point(body.pos + Vector2(0.0, -20.0)):
				revive(body)
	if not authority:
		return
	for m: MoverState in movers:
		if not m.down and m.present:
			m.hp = minf(balance.max_hp, m.hp + balance.hp_regen_per_sec * dt)


## Host: back on their feet with a third of their health.
func revive(m: MoverState) -> void:
	if not m.down:
		return
	if m.dragged_by >= 0:
		movers[m.dragged_by].rescues += 1
		stop_drag(movers[m.dragged_by])
	m.down = false
	m.hp = balance.max_hp * balance.revive_share
	m.stun = 0.8
	events.append({"type": &"revived", "mover": m.id, "position": m.pos})


# --- spare-mover jobs (Phase 15A.4) -------------------------------------------


## A mate lighting the way for carrier `m`: empty-handed, with a flashlight,
## on their feet near them in the same row (-1 = nobody).
func lit_by(m: MoverState) -> int:
	for o: MoverState in movers:
		if o == m or not o.present or o.down or o.hidden or o.item != null or o.dragging >= 0 or o.stun > 0.0:
			continue
		if o.tool == null or o.tool.light_radius_mul <= 1.0 or o.lane != m.lane:
			continue
		if absf(o.pos.x - m.pos.x) <= balance.helper_light_radius and absf(o.pos.y - m.pos.y) <= balance.helper_light_radius:
			return o.id
	return -1


## A mate waiting in the van's drop frame with free hands packs what arrives
## (-1 = nobody): deliveries are worth loader_bonus more.
func loader_at_van(carriers: Array[int]) -> int:
	for o: MoverState in movers:
		if carriers.has(o.id) or not o.present or o.down or o.item != null or o.dragging >= 0 or o.lane != delivery_lane:
			continue
		if delivery_zone.has_point(o.pos + Vector2(0.0, -20.0)):
			return o.id
	return -1


# --- movers ----------------------------------------------------------------


func _step_mover(m: MoverState, dt: float) -> void:
	var edges: Vector2i = m.take_edges()
	m.prev_x = m.pos.x
	if m.stun > 0.0:
		m.stun -= dt
	if m.down:
		# Out cold: no input; lies where it fell, or goes where it is dragged.
		m.vel.x = 0.0
		m.vdepth = 0.0
		if m.dragged_by < 0:
			walk_body(m, dt)
		return
	if m.hide >= 0:
		# In a hiding spot: keep still; E gets out.
		_step_hidden(m, edges.y == 1)
		return
	if edges.y == 1 and m.stun <= 0.0:
		# Grab: letting go of a dragged mover; an item grip first; empty hands
		# and no grip near = a downed mate to drag, the van rack, a hiding spot.
		var hook: int = -1
		var spot: int = -1
		var body: int = -1
		var letting_go: bool = m.dragging >= 0
		if letting_go:
			if authority:
				stop_drag(m)
			else:
				events.append({"type": &"drag_request", "mover": m.id, "target": -1})
		elif m.item == null and nearest_free_grip(m, balance.grab_radius).x < 0:
			body = downed_near(m)
			if body < 0 and rack != null:
				hook = rack.hook_near(m.pos, balance.rack_reach, m.id)
			if body < 0 and hook < 0:
				spot = hide_near(m)
		if letting_go:
			pass
		elif body >= 0:
			if authority:
				start_drag(m, movers[body])
			else:
				events.append({"type": &"drag_request", "mover": m.id, "target": body})
		elif spot >= 0:
			if authority:
				enter_hide(m, spot)
			else:
				events.append({"type": &"hide_request", "mover": m.id, "spot": spot})
		elif hook >= 0:
			var hold: bool = rack.holders[hook] != m.id
			if authority:
				request_gear(m, hook, hold)
			else:
				events.append({"type": &"gear_request", "mover": m.id, "hook": hook, "hold": hold})
		elif not authority:
			events.append({"type": &"grab_request", "mover": m.id, "hold": m.item == null})
		elif m.item != null:
			release(m)
		else:
			try_grab(m)

	# Speed by mass; one holder of a 2-grip item drags the free end.
	var mul: float = 1.0
	if m.item != null:
		mul = m.item.data.speed_factor
		if m.item.data.grips == 2 and m.item.holder_count() == 1:
			mul *= balance.drag_speed_mul
	if m.tool != null:
		mul *= m.tool.speed_mul * (m.tool.stairs_speed_mul if m.on_stairs else 1.0)
	# A mate with a flashlight lighting the way (spare-mover job, 15A.4): the
	# dark does not slow a carrier and the stairs go faster.
	var lit: bool = m.item != null and lit_by(m) >= 0
	if lit and m.on_stairs:
		mul *= balance.helper_light_stairs_mul
	# Power out (PowerGrid): feeling the way in the dark, unless you have a flashlight.
	if dark_walk_mul < 1.0 and not lit and (m.tool == null or m.tool.light_radius_mul <= 1.0):
		mul *= dark_walk_mul
	if m.dragging >= 0:
		mul *= balance.drag_body_speed_mul
	m.speed_mul = mul

	var dir: float = 0.0 if m.stun > 0.0 else clampf(m.move, -1.0, 1.0)
	# A 3D walk on the floor: A / D along the row and W / S into the room are
	# one input vector and one velocity (px/s; depth is scaled to px through
	# depth_scale), speeding up and slowing down as a whole, the same speed in
	# every direction and no faster on a diagonal. In the air the velocity
	# keeps its momentum; on a flight only the along-the-row part is used.
	var want_d: float = 0.0
	var walking_floor: bool = m.grounded and not m.on_stairs
	if m.stun <= 0.0 and walking_floor:
		want_d = (1.0 if m.climb else 0.0) - (1.0 if m.back else 0.0)
	var depth_scale: float = HouseLayout.M_PER_PX / HouseLayout.DEPTH_UNIT_M * balance.depth_speed_mul
	var v := Vector2(m.vel.x, m.vdepth / depth_scale)
	if m.stun <= 0.0:
		var input := Vector2(dir, want_d)
		if input.length() > 1.0:
			input = input.normalized()
		# Pace is the player's own choice (mouse wheel); two carriers must pick
		# about the same one (see the slip in _pose_held).
		var target: Vector2 = input * balance.base_walk_speed * mul * clampf(m.pace, balance.pace_min, 1.0)
		var acc: float = (balance.accel if input != Vector2.ZERO else balance.decel) * maxf(balance.accel_min_factor, mul)
		# Tiles: stopping (or turning) with a load takes a slide.
		if m.grounded and not m.on_stairs and m.item != null and surfaces.slick_at(m.pos, m.lane):
			acc *= balance.slick_grip
		if not m.grounded:
			# Steering in the air is weaker.
			acc *= balance.air_control
		v = v.move_toward(target, acc * dt)
	else:
		v *= pow(balance.stun_friction, dt)
	m.vel.x = v.x
	m.vdepth = 0.0 if m.on_stairs else v.y * depth_scale
	if dir != 0.0:
		m.face = 1 if dir > 0.0 else -1
	if m.grounded and edges.x == 1 and m.stun <= 0.0:
		var jump: float = balance.jump_speed
		if m.item != null:
			jump = balance.jump_speed_carrying * maxf(balance.jump_carry_min_factor, mul)
		elif boost_helper(m) >= 0:
			# Off a mate's cupped hands ("Подсадить"): higher.
			jump *= balance.boost_mul
			events.append({"type": &"boosted", "mover": m.id, "helper": boost_helper(m), "position": m.pos, "lane": m.lane})
		m.vel.y = -jump
		m.grounded = false
		m.from_stairs = m.on_stairs
		m.on_stairs = false
		# Jumping is heard: the take-off thump (and the landing below).
		_noise(balance.jump_noise, m.pos, true, &"jump", m)

	m.pos.x += m.vel.x * dt
	m.pos.x = surfaces.clamp_x(m.prev_x, m.pos.x, m.pos.y, balance.body_margin, m.lane)
	# Furniture, the walls between rooms and the stairs stop you (entering, not
	# leaving: nobody gets trapped).
	if not m.on_stairs and surfaces.blocked(m.pos.x, m.depth, m.pos.y, m.lane) and not surfaces.blocked(m.prev_x, m.depth, m.pos.y, m.lane):
		m.pos.x = m.prev_x
		m.vel.x = 0.0
	# Deep in a doorway the door frame holds you in.
	if m.depth > balance.depth_free_max + 0.01:
		var in_door: int = surfaces.door_at(Vector2(m.prev_x, m.pos.y), m.lane)
		if in_door >= 0:
			var span: Vector2 = surfaces.door_span(in_door)
			m.pos.x = clampf(m.pos.x, span.x, span.y)
	var pushing: float = m.vel.x
	var landing: float = walk_body(m, dt)
	_mishaps(m, dt, pushing)
	_step_depth(m, dt, want_d)

	_land_noise(m, landing)
	# A hard landing hurts (a mattress catches you).
	if authority and landing > balance.fall_hurt_speed and not cushion_at(m.pos.x, m.pos.y, m.lane):
		hurt(m, (landing - balance.fall_hurt_speed) * balance.fall_hurt_per_speed)
	m.was_grounded = m.grounded
	_step_noise(m, dt)


## Stamina, trips and stubbed toes (the comic part of carrying).
func _mishaps(m: MoverState, dt: float, pushing: float) -> void:
	m.tumble = maxf(0.0, m.tumble - dt)
	if m.stun <= 0.0:
		m.mishap = &""
	m.stub_cooldown = maxf(0.0, m.stub_cooldown - dt)
	if m.item == null:
		m.stamina = minf(1.0, m.stamina + balance.stamina_regen * dt)
	elif m.stun <= 0.0:
		var load: float = maxf(0.05, balance.stamina_load_base - m.item.data.speed_factor) / maxf(1.0, m.item.holder_count())
		var moving: bool = absf(m.vel.x) > 5.0
		# Fear (an awake monster close by, MoverState.fear) empties the arms faster.
		m.stamina -= balance.stamina_drain * load * (1.0 if moving else balance.stamina_still_mul) * (1.0 + (balance.fear_stamina_mul - 1.0) * m.fear) * dt
		if m.stamina <= 0.0:
			m.stamina = 0.0
			events.append({"type": &"exhausted", "mover": m.id, "position": m.pos})
			m.mishap = &"exhausted"
			_let_go(m)
			m.stun = maxf(m.stun, balance.exhausted_stun)
			_noise(balance.exhausted_noise, m.pos, true, &"bump", m)
			return
		# Rushing with a load when tired: now and then a foot catches.
		# A mate lighting the way (lit_by): no stumbling.
		if m.stun <= 0.0 and m.grounded and absf(m.vel.x) > 20.0 and m.pace >= balance.trip_min_pace and m.stamina < balance.trip_below_stamina and lit_by(m) < 0:
			var chance: float = balance.trip_chance * (balance.trip_stairs_mul if m.on_stairs else 1.0) * dt
			if surfaces.slick_at(m.pos, m.lane):
				chance *= balance.slick_trip_mul
			if rng.randf() < chance:
				events.append({"type": &"tripped", "mover": m.id, "position": m.pos})
				m.mishap = &"trip"
				_let_go(m)
				m.stun = maxf(m.stun, balance.trip_stun)
				m.tumble = balance.trip_stun
				_noise(balance.trip_noise, m.pos, true, &"bump", m)
				return
	# Walked into a wall at speed: a stubbed toe.
	if m.stun <= 0.0 and m.grounded and m.stub_cooldown <= 0.0 and absf(pushing) >= balance.stub_speed and absf(m.pos.x - m.prev_x) < absf(pushing) * dt * 0.25:
		m.stub_cooldown = balance.stub_cooldown
		m.stun = balance.stub_stun
		m.vel.x = 0.0
		events.append({"type": &"stubbed", "mover": m.id, "position": m.pos})
		m.mishap = &"stub"
		_noise(balance.stub_noise, m.pos, true, &"bump", m)


## Lets go of the held item: at once on the host, as a request from a client.
func _let_go(m: MoverState) -> void:
	if m.item == null:
		return
	if authority:
		release(m)
	else:
		events.append({"type": &"grab_request", "mover": m.id, "hold": false})


## W walks into the room, S back towards the front (MoverState.depth). Only
## in a doorway can you reach the back wall; walking on at the wall takes you
## through into the row behind (S at its front brings you back). At a stair
## foot W is the stairs. Carrying a 2-grip item, the whole crew goes along.
## Moves along depth by m.vdepth (set with the walk in _step_mover).
func _step_depth(m: MoverState, dt: float, want: float) -> void:
	m.take_depth_edge()
	if m.on_stairs:
		return
	var door: int = surfaces.door_at(m.pos, m.lane) if m.grounded and not m.on_stairs else -1
	# A jammed doorway (DoorJam) is just wall for movers.
	if door >= 0 and surfaces.is_jammed(door):
		door = -1
	var cap: float = 1.0 if door >= 0 else balance.depth_free_max
	var before: float = m.depth
	if m.depth > cap:
		# Walked out of a doorway while deep in it: step back into the room.
		m.depth = maxf(cap, m.depth - absf(m.vdepth) * dt - 0.02)
	else:
		m.depth = m.depth + m.vdepth * dt
		if m.depth < balance.depth_min or m.depth > cap:
			m.depth = clampf(m.depth, balance.depth_min, cap)
			m.vdepth = 0.0
	if surfaces.blocked(m.pos.x, m.depth, m.pos.y, m.lane) and not surfaces.blocked(m.pos.x, before, m.pos.y, m.lane):
		m.depth = before
		m.vdepth = 0.0
	if door < 0 or want == 0.0:
		return
	var to: int = surfaces.through(door, m.lane)
	if want > 0.0 and m.depth >= 1.0 and to > m.lane:
		set_lane(m, to)
		_set_crew_depth(m, 0.0)
	elif want < 0.0 and m.depth <= 0.0 and to < m.lane:
		set_lane(m, to)
		_set_crew_depth(m, 1.0)
	else:
		return
	events.append({"type": &"door", "mover": m.id, "position": m.pos, "lane": to})


func _set_crew_depth(m: MoverState, depth: float) -> void:
	m.depth = depth
	if m.item == null:
		return
	for h: int in m.item.holders:
		if h >= 0:
			movers[h].depth = depth


## Moves a mover to another lane, with the item it carries and its partner.
func set_lane(m: MoverState, lane: int) -> void:
	m.lane = lane
	m.lane_stamp = tick
	if m.item == null:
		return
	m.item.lane = lane
	for h: int in m.item.holders:
		if h >= 0 and h != m.id:
			movers[h].lane = lane
			movers[h].lane_stamp = tick


## Two holders in different lanes (a remote partner stepped through a door):
## the one who changed lanes last leads, and the item goes with them.
func _sync_lanes(it: ItemState, m0: MoverState, m1: MoverState) -> void:
	if m0.lane != m1.lane:
		var lead: MoverState = m0 if m0.lane_stamp >= m1.lane_stamp else m1
		var other: MoverState = m1 if lead == m0 else m0
		other.lane = lead.lane
		other.lane_stamp = lead.lane_stamp
	it.lane = m0.lane


## A hard landing is loud; with an item in hands it is louder still.
func _land_noise(m: MoverState, landing: float) -> void:
	if cushion_at(m.pos.x, m.pos.y, m.lane):
		return
	var amount: float = 0.0
	if landing > balance.land_noise_speed:
		amount += balance.land_noise
	if landing > balance.carry_land_speed and m.item != null:
		amount += balance.carry_land_noise
	_noise(amount, m.pos, true, &"land", m)


## Jumps of a mover moved by the network, seen as changes of its grounded flag.
func _remote_jump_noise(m: MoverState) -> void:
	if m.grounded != m.was_grounded:
		if not m.grounded and m.vel.y < 0.0:
			_noise(balance.jump_noise, m.pos, true, &"jump", m)
		elif m.grounded:
			_land_noise(m, m.air_fall_speed)
		m.air_fall_speed = 0.0
	if not m.grounded:
		m.air_fall_speed = maxf(m.air_fall_speed, m.vel.y)
	m.was_grounded = m.grounded


## Heavy steps: continuous, quiet noise (does not reset decay), x on stairs.
func _step_noise(m: MoverState, dt: float) -> void:
	if m.item != null and m.grounded and absf(m.vel.x) > balance.step_noise_min_speed:
		var mul_stairs: float = balance.stairs_step_noise_mul if m.on_stairs else 1.0
		var mul_tool: float = m.tool.step_noise_mul if m.tool != null else 1.0
		_noise(m.item.data.carry_noise_per_sec * mul_stairs * mul_tool * dt, m.pos, false, &"step", m)


## Keeps a body (mover or monster) on floors/stairs, applies gravity. Public so
## AI bodies outside `movers` walk by the same rules. Returns the vertical speed
## of a landing this step (0 if none).
func walk_body(m: MoverState, dt: float) -> float:
	# Movers (not monsters) find closed flights shut (WalkSurfaces.closed_stairs).
	surfaces.mover_query = m.id >= 0
	var landing: float = _walk_body(m, dt)
	surfaces.mover_query = false
	return landing


func _walk_body(m: MoverState, dt: float) -> float:
	if m.grounded:
		# Holding "climb" at a stair foot lets the stairs into the query.
		var stairs_ok: bool = m.on_stairs
		# (Monsters step on only with "climb": their depth is left deep by the last
		# flight, and walking past a foot must not pull them back onto it.)
		if not stairs_ok and ((m.climb and m.id < 0) or (m.id >= 0 and m.depth >= HouseLayout.STAIR_BAND - 0.1)) and surfaces.stairs_foot_near(m.pos, balance.stairs_entry_radius, m.lane) != null:
			stairs_ok = true
		var s: WalkSurfaces.Hit = surfaces.surface_at(m.pos.x, m.pos.y - balance.step_up, -INF if stairs_ok else INF, m.lane)
		if (s == null or s.y - m.pos.y > balance.snap_down) and _on_stair_band(m):
			# Walked off the end of a floor at the back: the flight continuing it
			# catches the mover.
			s = surfaces.surface_at(m.pos.x, m.pos.y - balance.step_up, -INF, m.lane)
		if s != null and s.y - m.pos.y <= balance.snap_down:
			m.pos.y = s.y
			m.vel.y = 0.0
			m.on_stairs = s.stairs
			if s.stairs:
				# On a flight you are at the back, where the stairs are.
				m.depth = HouseLayout.STAIR_BAND + 0.25
		else:
			m.grounded = false
			m.on_stairs = false
	if not m.grounded:
		m.vel.y += balance.gravity * dt
		var ny: float = m.pos.y + m.vel.y * dt
		if m.vel.y >= 0.0:
			# Falling bodies land on a flight only where the flight really is (its
			# depth; standing in front of the stairs a jump comes down on the floor,
			# never pulled onto them). A jump that took off from the flight also
			# lands on it when it met the slope from just below (jumping up it).
			var flight: bool = m.id < 0 or m.depth >= HouseLayout.STAIR_BAND + 0.2
			var catch: float = balance.stairs_catch if flight and (m.id < 0 or m.from_stairs) else 0.0
			var s: WalkSurfaces.Hit = surfaces.surface_at(m.pos.x, m.pos.y - 1.0 - catch, m.pos.y - 1.0 - catch if flight else INF, m.lane)
			if s != null and ny >= s.y:
				var impact: float = m.vel.y
				m.pos.y = s.y
				m.vel.y = 0.0
				m.grounded = true
				m.on_stairs = s.stairs
				m.from_stairs = false
				return impact
		m.pos.y = ny
		if m.pos.y > fall_limit_y:
			m.pos = respawn_point
			m.vel = Vector2.ZERO
			m.grounded = true
			m.on_stairs = false
	return 0.0



## Deep enough in the room to be on (or step onto) a staircase. Monsters walk
## the flight wherever they are.
func _on_stair_band(m: MoverState) -> bool:
	return m.id < 0 or m.on_stairs or m.depth >= HouseLayout.STAIR_BAND - 0.1

# --- held items ------------------------------------------------------------


func _set_center(it: ItemState, mid: Vector2, a: float) -> void:
	var inset: float = it.data.height * 0.5 - balance.grip_inset
	it.center = mid + ItemState.up_vec(a) * inset
	it.angle = a


func _layout_free(it: ItemState) -> void:
	it.center = it.base + ItemState.up_vec(it.angle) * it.data.height * 0.5


func _pose_held(it: ItemState, dt: float) -> void:
	var data: ItemData = it.data
	it.dragging = false
	it.tension = 0.0

	if data.grips == 1:
		var m: MoverState = movers[it.holders[0]]
		it.lane = m.lane
		_set_center(it, hand(m) + Vector2(0.0, balance.one_grip_hang), 0.0)
		it.base = it.center + Vector2(0.0, data.height * 0.5)
		it.vel = Vector2(m.vel.x, 0.0)
		return

	var ideal: float = data.ideal_grip_spacing(balance)
	if it.holder_count() == 2:
		# Rigid bar between two hands: tilt comes from the height difference
		# (the stairs puzzle). Distance is the real hand-to-hand distance, so a
		# holder on the stairs counts the climb too.
		var m0: MoverState = movers[it.holders[0]]
		var m1: MoverState = movers[it.holders[1]]
		_sync_lanes(it, m0, m1)
		var h0: Vector2 = hand(m0)
		var h1: Vector2 = hand(m1)
		var d: Vector2 = h1 - h0
		var dist: float = d.length()
		_set_center(it, (h0 + h1) * 0.5, _norm_angle(atan2(d.y, d.x)))
		# Tension: past tension_start x ideal both holders are pulled together.
		var pull_from: float = ideal * balance.tension_start
		if dist > pull_from:
			var excess: float = dist - pull_from
			var sx: float = signf(d.x) if d.x != 0.0 else 1.0
			var k: float = minf(1.0, dt * balance.tension_pull_rate)
			m0.pos.x += sx * excess * 0.5 * k
			m1.pos.x -= sx * excess * 0.5 * k
			it.tension = clampf(excess / (ideal * (balance.slip_ratio - balance.tension_start)), 0.0, 1.0)
		# Straps hold longer: the stronger tool of the two counts.
		var grip_mul: float = maxf(_grip_mul(m0), _grip_mul(m1))
		# Past tension_break x ideal (a fall, a knockback: a jump in one step) the
		# whole grip tears and the item falls.
		if authority and dist > ideal * balance.tension_break * grip_mul:
			var at: Vector2 = it.center
			release(m0)
			release(m1)
			events.append({"type": &"grip_broken", "item": it.id, "position": at})
			return
		# Walking out of step: the pull is gentle, so a pace gap of more than
		# about a third stretches the bar past slip_ratio and the one lagging
		# behind loses their end. That corner hits the floor; the other carrier
		# keeps the item and drags it.
		var slack: float = 0.0 if m0.simulated and m1.simulated else balance.slip_net_slack
		if authority and dist > ideal * balance.slip_ratio * grip_mul + slack:
			var lag: MoverState = _laggard(m0, m1)
			var corner: Vector2 = grip_pos(it, lag.grip)
			release(lag)
			events.append({"type": &"corner_drop", "item": it.id, "mover": lag.id, "position": corner})
			_noise(balance.corner_drop_noise, corner, true, &"impact", lag)
			var wear: float = balance.corner_drop_damage * data.fragility
			if wear >= 1.0:
				it.integrity = maxf(0.0, it.integrity - wear)
				lag.damage_caused += wear
				events.append({"type": &"damage", "item": it.id, "amount": wear, "integrity": it.integrity})
			return
		it.base = it.center + Vector2(0.0, data.height * 0.5)
		it.vel = Vector2((m0.vel.x + m1.vel.x) * 0.5, 0.0)
		return

	# One holder on a 2-grip item: the free end falls onto the floor and is
	# dragged behind on a rope of `ideal` length. Dragging scrapes loudly.
	var k_idx: int = 0 if it.holders[0] >= 0 else 1
	var holder: MoverState = movers[it.holders[k_idx]]
	it.lane = holder.lane
	var h: Vector2 = hand(holder)
	# The dragged end rests on stairs only if the holder uses them or they are
	# below the holder (the end hangs down the stairwell behind).
	var stairs_min: float = -INF if holder.on_stairs else holder.pos.y - balance.step_up
	it.free_end_vy += balance.gravity * dt
	it.free_end.y += it.free_end_vy * dt
	var s: WalkSurfaces.Hit = surfaces.surface_at(it.free_end.x, it.free_end.y - balance.drag_end_probe, stairs_min, it.lane)
	if s != null and it.free_end.y >= s.y - balance.drag_end_lift:
		it.free_end.y = s.y - balance.drag_end_lift
		it.free_end_vy = 0.0
		it.dragging = true
	var rope: Vector2 = it.free_end - h
	var rope_len: float = rope.length()
	if rope_len > ideal:
		it.free_end = h + rope * ideal / rope_len
	s = surfaces.surface_at(it.free_end.x, it.free_end.y - balance.drag_end_probe, stairs_min, it.lane)
	if s != null and it.free_end.y > s.y - balance.drag_end_lift:
		it.free_end.y = s.y - balance.drag_end_lift
		it.dragging = true
	# Keep grip 0 on the left end of the bar so grip math stays consistent.
	var a: float
	if k_idx == 0:
		a = atan2(it.free_end.y - h.y, it.free_end.x - h.x)
	else:
		a = atan2(h.y - it.free_end.y, h.x - it.free_end.x)
	_set_center(it, (h + it.free_end) * 0.5, _norm_angle(a))
	it.base = it.center + Vector2(0.0, data.height * 0.5)
	it.vel = Vector2(holder.vel.x, 0.0)
	if it.dragging and absf(holder.vel.x) > balance.drag_min_speed:
		# Loud (resets decay) but small per step, so no ring.
		var drag_mul: float = holder.tool.drag_noise_mul if holder.tool != null else 1.0
		_noise(balance.drag_noise_per_sec * drag_mul * dt, it.free_end, true, &"drag", holder)
		it.scrape_timer -= dt
		if it.scrape_timer <= 0.0:
			it.scrape_timer = balance.scrape_interval
			events.append({"type": &"scrape", "position": it.free_end})


# --- free items ------------------------------------------------------------


func _step_free(it: ItemState, dt: float) -> void:
	var target_angle: float = 0.0
	var start_x: float = it.base.x
	# Items see stairs only at or below their own height (see WalkSurfaces).
	if not it.grounded:
		it.vel.y += balance.gravity * dt
		if it.roped:
			it.vel = Vector2(0.0, minf(it.vel.y, balance.rope_speed))
			_noise(balance.rope_noise_per_sec * dt, it.center, false, &"rope", _blame(it), it.lane)
		var nb: float = it.base.y + it.vel.y * dt
		it.base.x += it.vel.x * dt
		var landed: bool = false
		if it.vel.y >= 0.0:
			var s: WalkSurfaces.Hit = surfaces.surface_at(it.base.x, it.base.y - 2.0, it.base.y - 2.0, it.lane)
			if s != null and nb >= s.y:
				var hit: float = it.vel.y * (balance.cushion_keep if cushion_at(it.base.x, s.y, it.lane, it) else 1.0)
				_impact(it, hit)
				it.roped = false
				it.base.y = s.y
				it.vel.y = 0.0
				it.vel.x *= balance.landing_keep
				it.grounded = true
				landed = true
		if not landed:
			it.base.y = nb
			if it.base.y > fall_limit_y:
				it.base = respawn_point
				it.vel = Vector2.ZERO
	else:
		var probe: float = it.base.y - balance.step_up
		var s: WalkSurfaces.Hit = surfaces.surface_at(it.base.x, probe, probe, it.lane)
		if s != null and s.stairs:
			# Unheld items slide down the stairs.
			it.vel.x += balance.stairs_slide_factor * balance.gravity * sin(s.angle) * dt
		else:
			it.vel.x = move_toward(it.vel.x, 0.0, balance.item_friction * dt)
		it.vel.x = clampf(it.vel.x, -balance.item_max_slide_speed, balance.item_max_slide_speed)
		var was_stairs: bool = s != null and s.stairs
		it.base.x += it.vel.x * dt
		probe = it.base.y - balance.step_up
		var s2: WalkSurfaces.Hit = surfaces.surface_at(it.base.x, probe, probe, it.lane)
		if s2 != null and s2.y - it.base.y <= balance.snap_down:
			it.base.y = s2.y
			target_angle = s2.angle
			# Sliding off the stairs onto the floor hits it hard.
			if was_stairs and not s2.stairs and absf(it.vel.x) > balance.stairs_bottom_hit_speed:
				_impact(it, absf(it.vel.x) * balance.stairs_bottom_hit_mul)
				it.vel.x *= balance.stairs_bottom_keep
		else:
			it.grounded = false
	var moved_x: float = it.base.x
	it.base.x = surfaces.clamp_x(start_x, it.base.x, it.base.y, it.data.length * 0.5, it.lane)
	if it.base.x != moved_x:
		it.vel.x = 0.0
	it.angle = lerp_angle(it.angle, target_angle, minf(1.0, dt * balance.item_turn_rate))
	_layout_free(it)


## A cushion item (a mattress) lying on the floor at `y` under `x` in `lane`.
func cushion_at(x: float, y: float, lane: int, except: ItemState = null) -> bool:
	for c: ItemState in items:
		if c == except or not c.data.cushion or c.delivered or c.is_held() or not c.grounded or c.lane != lane:
			continue
		if absf(c.base.y - y) < 6.0 and absf(x - c.center.x) < c.data.length * 0.5 + 10.0:
			return true
	return false


func _impact(it: ItemState, speed: float) -> void:
	if speed < balance.impact_noise_speed:
		return
	var amount: float = minf(balance.impact_noise_max, (speed - balance.impact_noise_offset) / balance.impact_noise_div)
	_noise(amount, it.center, true, &"impact", _blame(it), it.lane)
	events.append({"type": &"thud", "position": it.center, "speed": speed, "item": it.id})
	if speed > balance.impact_damage_speed:
		_hurt(it, (speed - balance.impact_damage_speed) / balance.impact_damage_div)


func _hurt(it: ItemState, amount: float) -> void:
	amount *= it.data.fragility
	if amount < 1.0:
		return
	it.integrity = maxf(0.0, it.integrity - amount)
	var who: MoverState = _blame(it)
	if who != null:
		who.damage_caused += amount
	events.append({"type": &"damage", "item": it.id, "amount": amount, "integrity": it.integrity})


func _deliver(it: ItemState) -> void:
	# Remember who carried it in before the holders are cleared.
	var carriers: Array[int] = []
	for h: int in it.holders:
		if h >= 0:
			carriers.append(h)
	for i: int in 2:
		var id: int = it.holders[i]
		if id >= 0:
			movers[id].item = null
			movers[id].grip = -1
			it.holders[i] = -1
	it.delivered = true
	var value: int = roundi(it.data.delivered_value(it.integrity) * pay_mul)
	# A mate packing at the van (spare-mover job): careful loading pays more.
	var loader: int = loader_at_van(carriers)
	var bonus: int = roundi(value * balance.loader_bonus) if loader >= 0 else 0
	if loader >= 0:
		movers[loader].loads += 1
	value += bonus
	money += value
	for h: int in carriers:
		movers[h].hauled_value += roundi(float(value) / carriers.size())
	events.append({"type": &"delivered", "item": it.id, "value": value, "loader": loader, "bonus": bonus})


## `lane`: where it is heard from (-1 = the lane of `by`, or the front row).
func _noise(amount: float, at: Vector2, loud: bool, kind: StringName, by: MoverState = null, lane: int = -1) -> void:
	if amount <= 0.0 or not authority:
		return
	# A cursed thing in your hands makes everything you do louder.
	if by != null and by.item != null:
		amount *= by.item.data.carried_noise_mul
	if by != null:
		by.noise_made += amount
	if lane < 0:
		lane = by.lane if by != null else 0
	events.append({"type": &"noise", "amount": amount, "position": at, "loud": loud, "kind": kind, "lane": lane, "mover": by.id if by != null else -1})


## Who is to blame for what an item does: a holder, else whoever let go last.
func _blame(it: ItemState) -> MoverState:
	for h: int in it.holders:
		if h >= 0:
			return movers[h]
	return movers[it.last_holder] if it.last_holder >= 0 and it.last_holder < movers.size() else null


## The holder behind in the direction the pair walks (the slower one when
## they stand).
func _laggard(m0: MoverState, m1: MoverState) -> MoverState:
	var walk: float = m0.vel.x + m1.vel.x
	if absf(walk) < 10.0:
		return m0 if absf(m0.vel.x) < absf(m1.vel.x) else m1
	var behind_is_0: bool = (m0.pos.x < m1.pos.x) == (walk > 0.0)
	return m0 if behind_is_0 else m1


func _grip_mul(m: MoverState) -> float:
	return m.tool.grip_break_mul if m.tool != null else 1.0


## Item specials from ItemData: spilling when tilted (aquarium), chiming on its
## own (a striking clock). Host/solo only.
func _item_specials(it: ItemState, dt: float) -> void:
	var d: ItemData = it.data
	if d.tilt_noise_per_sec > 0.0 and absf(it.angle) > d.tilt_threshold:
		_noise(d.tilt_noise_per_sec * dt, it.center, true, &"spill", _blame(it), it.lane)
		if d.tilt_damage_per_sec > 0.0:
			it.integrity = maxf(0.0, it.integrity - d.tilt_damage_per_sec * dt)
		it.scrape_timer -= dt
		if it.scrape_timer <= 0.0:
			it.scrape_timer = balance.scrape_interval
			events.append({"type": &"spill", "item": it.id, "position": it.center})
	if d.jingle_noise_per_sec > 0.0 and it.is_held():
		var h: MoverState = _blame(it)
		if h != null and absf(h.vel.x) > d.jingle_speed:
			_noise(d.jingle_noise_per_sec * dt, it.center, true, &"chime", h, it.lane)
			it.chime_timer -= dt
			if it.chime_timer <= 0.0:
				it.chime_timer = 0.5
				events.append({"type": &"jingle", "item": it.id, "position": it.center})
	if d.chime_noise > 0.0:
		it.chime_timer -= dt
		if it.chime_timer <= 0.0:
			it.chime_timer = rng.randf_range(d.chime_interval_min, d.chime_interval_max)
			_noise(d.chime_noise, it.center, true, d.chime_kind, null, it.lane)
			events.append({"type": &"chime", "item": it.id, "position": it.center})

	if it.unhooker >= 0:
		_unhook(it, dt)
	if d.flee_speed > 0.0 and not it.is_held() and not it.delivered and it.grounded:
		# A cat: walks away from whoever comes close.
		var near: MoverState = null
		for m: MoverState in movers:
			var dx: float = absf(m.pos.x - it.center.x)
			if m.present and m.lane == it.lane and absf(m.pos.y - it.base.y) < 60.0 and dx < d.flee_radius \
					and (near == null or dx < absf(near.pos.x - it.center.x)):
				near = m
		if near != null:
			it.vel.x = signf(it.center.x - near.pos.x + 0.01) * d.flee_speed


## Unhooking a fixed item: the mover must stay close; it comes off into their
## hands after ItemData.unhook_time, noisily. Walking off stops it.
func _unhook(it: ItemState, dt: float) -> void:
	var m: MoverState = movers[it.unhooker] if it.unhooker < movers.size() else null
	if m == null or not m.present or m.item != null or m.stun > 0.0 or m.lane != it.lane \
			or hand(m).distance_to(it.center) > balance.grab_radius * 1.6:
		it.unhooker = -1
		return
	it.attached -= dt
	_noise(it.data.unhook_noise_per_sec * dt, it.center, true, &"unhook", m, it.lane)
	if it.attached <= 0.0:
		it.attached = 0.0
		it.unhooker = -1
		try_grab(m)


## True when a mover simulated here holds the item (a client poses those itself).
func held_locally(it: ItemState) -> bool:
	for h: int in it.holders:
		if h >= 0 and movers[h].simulated:
			return true
	return false


## Folds an angle into (-PI/2, PI/2]: a bar has no "front", only a tilt.
static func _norm_angle(a: float) -> float:
	while a > PI * 0.5:
		a -= PI
	while a <= -PI * 0.5:
		a += PI
	return a
