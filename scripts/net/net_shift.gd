class_name NetShift
extends Node
## Network glue for one shift, child of House when NetService is online.
## Host authoritative, as the design says:
##   - The host simulates items, the monster, noise, money and the clock and
##     sends snapshots (SEND_RATE per second, unreliable) plus gameplay events
##     (reliable) to every client.
##   - Each client moves its own mover locally (no input delay) and sends only
##     that state; grab/release become requests the host carries out. The host
##     computes the client's step noise itself: clients are never trusted for
##     noise or item positions.
##   - Everything remote is shown through SnapshotBuffer: sampled INTERP_DELAY
##     in the past so uneven packet arrival never shows as jitter. An item the
##     client holds is posed locally between its own hand and the partner's
##     smoothed hand, so it stays glued to the client's hands.

const SEND_RATE: float = 30.0
const INTERP_DELAY: float = 0.1
## Snapshot strides (floats / ints per mover or item).
const MOVER_F: int = 18
const ITEM_F: int = 13
const MONSTER_F: int = 11

## Gameplay events the host forwards to clients (for rings, toasts, popups).
const FORWARD: Array[StringName] = [&"delivered", &"damage", &"grip_broken", &"corner_drop", &"woke", &"left", &"caught", &"chime", &"thud", &"scrape", &"spill", &"grab", &"gear", &"tune", &"dash", &"thrown", &"rope", &"unhook", &"bite", &"hum", &"tidy", &"stole", &"house_event", &"whisper", &"hunt", &"lost", &"stomp", &"hide", &"unhide", &"sniff", &"found", &"gave_up", &"hurt", &"downed", &"drag", &"drag_end", &"revived", &"rush", &"lurk", &"emerge_warn", &"emerge", &"creep", &"tossed", &"horn", &"mutter", &"jingle", &"ping", &"high_five", &"thunder", &"tool_given", &"prank"]

var house: House
var sim: CarrySim
var is_host: bool = false
## Mover index controlled on this machine.
var local_index: int = 0
## peer id -> mover index
var mover_of: Dictionary[int, int] = {}
## Peer ids in mover order (seat index = mover index).
var seats: PackedInt32Array = PackedInt32Array()

var _send_timer: float = 0.0
var _snaps := SnapshotBuffer.new()
## Host: peer id -> SnapshotBuffer of that client's own mover.
var _states: Dictionary[int, SnapshotBuffer] = {}
var _pending_events: Array[Dictionary] = []
var _outfit_sent: bool = false
## mover index -> encoded outfit (host collects them, snapshots share them).
var outfits: Dictionary[int, String] = {}


func setup(p_house: House, peers: PackedInt32Array) -> void:
	house = p_house
	sim = house.sim
	is_host = NetService.is_host()
	for i: int in peers.size():
		_take_seat(peers[i], i)
	local_index = mover_of.get(NetService.my_id(), 0)
	_snaps.delay = INTERP_DELAY
	sim.authority = is_host
	for i: int in sim.movers.size():
		sim.movers[i].simulated = i == local_index
	NetService.received.connect(_on_received)
	if is_host:
		EventBus.net_peer_joined.connect(_on_peer_joined)
		EventBus.net_peer_left.connect(_on_peer_left)


func _take_seat(peer: int, index: int) -> void:
	mover_of[peer] = index
	if seats.size() <= index:
		seats.resize(index + 1)
	seats[index] = peer
	if peer != 1 and not _states.has(peer):
		var buf := SnapshotBuffer.new()
		buf.delay = INTERP_DELAY
		_states[peer] = buf
	if peer != NetService.my_id():
		house.add_voice(peer, sim.movers[index])


## Host: a friend joined mid-shift (drop-in). Give them a mover and send them
## into the shift with the current seat list.
func _on_peer_joined(peer: int) -> void:
	if mover_of.has(peer) or house.over:
		return
	var m: MoverState = house.add_seat()
	m.simulated = false
	_take_seat(peer, m.id)
	NetService.send(peer, &"start", {"house": HouseGenerator.ref(house.house), "seats": seats, "rack": GameManager.van_tool_ids, "monsters": house.monsters.size(), "dropin": true, "order": String(GameManager.selected_order.id) if GameManager.selected_order != null else "", "order_mul": GameManager.order_mul, "night": String(GameManager.night.id) if GameManager.night != null else "", "rarity": String(GameManager.rarity.id) if GameManager.rarity != null else ""}, true)


## Host: a player left. Their mover drops what it holds and disappears.
func _on_peer_left(peer: int) -> void:
	if not mover_of.has(peer):
		return
	var m: MoverState = sim.movers[mover_of[peer]]
	if m.item != null:
		sim.release(m)
	m.present = false
	if sim.rack != null:
		sim.rack.drop_all(m.id)
		sim.apply_gear(m)
	_states.erase(peer)


## Before sim.step: write remote state into the sim.
func pre_step() -> void:
	var t: float = NetService.now()
	if is_host:
		for peer: int in _states:
			var s: Dictionary = _states[peer].sample(t)
			# A downed mover lies where the host (its dragger) puts it.
			if not s.is_empty() and not sim.movers[mover_of[peer]].down:
				_apply_mover(sim.movers[mover_of[peer]], s["a"]["s"], s["b"]["s"], s["k"], 0)
				sim.movers[mover_of[peer]].emote = int(s["b"].get("e", -1))
		return
	_apply_snapshot(t)


## After sim.step: send our part, forward events.
func post_step(delta: float) -> void:
	if is_host:
		for e: Dictionary in sim.events:
			_queue_event(e)
		for ms: MonsterSim in house.monsters:
			for e: Dictionary in ms.events:
				_queue_event(e)
	else:
		if not _outfit_sent:
			# Tell the host our outfit once (snapshots share it with everyone).
			_outfit_sent = true
			NetService.send(1, &"outfit", {"o": Outfit.encode(SaveManager.data.outfit)}, true)
		# Client: grab/release and gear are requests to the host.
		for e: Dictionary in sim.events:
			if e["type"] == &"grab_request":
				NetService.send(1, &"grab", {"hold": e["hold"]}, true)
			elif e["type"] == &"drag_request":
				NetService.send(1, &"drag", {"target": e["target"]}, true)
			elif e["type"] == &"hide_request":
				NetService.send(1, &"hide", {"spot": e["spot"]}, true)
			elif e["type"] == &"gear_request":
				NetService.send(1, &"gear", {"hook": e["hook"], "hold": e["hold"]}, true)
	_send_timer -= delta
	if _send_timer > 0.0:
		return
	_send_timer = 1.0 / SEND_RATE
	if is_host:
		NetService.send(0, &"snap", _snapshot(), false)
		if not _pending_events.is_empty():
			NetService.send(0, &"events", _pending_events.duplicate(), true)
			_pending_events.clear()
	else:
		var m: MoverState = sim.movers[local_index]
		NetService.send(1, &"state", {"t": NetService.now(), "s": _mover_floats(m), "e": m.emote}, false)


## Host: tells clients the shift is over (with stats only the host knows).
func send_end(won: bool, left_early: bool = false) -> void:
	if is_host:
		var awards: Array = Awards.compute(sim.movers, house.seat_names())
		var wakes: int = 0
		var stuns: int = 0
		for ms: MonsterSim in house.monsters:
			wakes += ms.wakes
			stuns += ms.catches
		var delivered := PackedByteArray()
		var integrity := PackedFloat32Array()
		for it: ItemState in sim.items:
			delivered.append(1 if it.delivered else 0)
			integrity.append(it.integrity)
		NetService.send(0, &"end", {"won": won, "left_early": left_early, "wakes": wakes,
			"stuns": stuns, "awards": awards, "money": sim.money, "time_left": house.time_left,
			"peak_noise": house._peak_noise, "delivered": delivered, "integrity": integrity}, true)


func request_depart_vote() -> void:
	if not is_host:
		NetService.send(1, &"depart_vote", {}, true)


## Host: an event made outside CarrySim / MonsterSim (the house power) goes out too.
func forward_event(e: Dictionary) -> void:
	_queue_event(e)


## Client: hand our last tool to the mate `to` (the host checks it).
func request_give(to: int) -> void:
	if not is_host:
		NetService.send(1, &"give", {"to": to}, true)


## Client: a ping goes to the host, which shows it to everyone.
func request_ping(e: Dictionary) -> void:
	if not is_host:
		NetService.send(1, &"ping", {"kind": String(e["kind"]), "position": e["position"], "lane": e["lane"], "item": e["item"]}, true)


## Client: holding E at a house event spot (the host checks where our mover is).
func request_fix(on: bool) -> void:
	if not is_host:
		NetService.send(1, &"fix", {"on": on}, true)


func _queue_event(e: Dictionary) -> void:
	var type: StringName = e["type"]
	if type == &"noise":
		# Only sounds that draw a ring matter to clients; the level comes in snapshots.
		if e["loud"] and e["amount"] >= GameManager.balance.ring_min_noise:
			_pending_events.append(e)
	elif FORWARD.has(type):
		_pending_events.append(e)


func _on_received(from: int, kind: StringName, data: Variant) -> void:
	match kind:
		&"state":
			if is_host and _states.has(from):
				_states[from].push(data["t"], NetService.now(), data)
		&"outfit":
			if is_host and mover_of.has(from):
				outfits[mover_of[from]] = str(data.get("o", ""))
				house.set_outfit(mover_of[from], Outfit.decode(outfits[mover_of[from]]))
		&"grab":
			if is_host and mover_of.has(from):
				sim.request_grab(sim.movers[mover_of[from]], data["hold"])
		&"gear":
			if is_host and mover_of.has(from):
				sim.request_gear(sim.movers[mover_of[from]], data["hook"], data["hold"])
		&"give":
			if is_host and mover_of.has(from):
				house.remote_give(mover_of[from], int(data.get("to", -1)))
		&"ping":
			if is_host and mover_of.has(from):
				house.remote_ping(mover_of[from], data)
		&"fix":
			if is_host and mover_of.has(from):
				house.set_remote_fix(mover_of[from], bool(data.get("on", false)))
		&"drag":
			if is_host and mover_of.has(from):
				sim.request_drag(sim.movers[mover_of[from]], int(data.get("target", -1)))
		&"hide":
			if is_host and mover_of.has(from):
				sim.request_hide(sim.movers[mover_of[from]], int(data.get("spot", -1)))
		&"depart_vote":
			if is_host and mover_of.has(from):
				house.request_depart_vote(mover_of[from])
		&"snap":
			if not is_host:
				_snaps.push(data["t"], NetService.now(), data)
		&"events":
			if not is_host:
				_on_events(data)
		&"end":
			if not is_host:
				# The reliable end can arrive before the last unreliable snapshot.
				# Apply the host's final tally before results, orders and save use it.
				sim.money = int(data.get("money", sim.money))
				house.time_left = float(data.get("time_left", house.time_left))
				house._peak_noise = float(data.get("peak_noise", house._peak_noise))
				var delivered: PackedByteArray = data.get("delivered", PackedByteArray())
				var integrity: PackedFloat32Array = data.get("integrity", PackedFloat32Array())
				for i: int in mini(sim.items.size(), delivered.size()):
					sim.items[i].delivered = delivered[i] != 0
					if i < integrity.size():
						sim.items[i].integrity = integrity[i]
				# Totals land on the first monster; results only sum them.
				for ms: MonsterSim in house.monsters:
					ms.wakes = 0
					ms.catches = 0
				house.monsters[0].wakes = data["wakes"]
				house.monsters[0].catches = data["stuns"]
				house.finish_from_host(data["won"], data.get("awards", []), data.get("left_early", false))


func _on_events(list: Array) -> void:
	var typed: Array[Dictionary] = []
	for e: Dictionary in list:
		typed.append(e)
		if e["type"] == &"caught" and e["mover"] == local_index:
			# The host caught us: stun and knock back our own mover here.
			var m: MoverState = sim.movers[local_index]
			var by: MonsterSim = house.monsters[clampi(e.get("monster", 0), 0, house.monsters.size() - 1)]
			var data: MonsterData = by.data
			var side: float = signf(m.pos.x - by.body.pos.x)
			m.stun = data.stun_time
			m.vel = Vector2(side * data.knockback.x, -data.knockback.y)
			m.grounded = false
			m.on_stairs = false
	house.dispatch(typed)


# --- snapshots ---------------------------------------------------------------


func _snapshot() -> Dictionary:
	var mf := PackedFloat32Array()
	var mh := PackedInt32Array()
	for m: MoverState in sim.movers:
		mf.append_array(_mover_floats(m))
		mf.append(m.stun)
		mf.append(float(m.present))
		mf.append(float(m.emote))
		mf.append(float(m.hide))
		mf.append_array([m.hp, float(m.down), float(m.dragging), float(m.dragged_by)])
		mh.append(m.item.id if m.item != null else -1)
		mh.append(m.grip)
	var itf := PackedFloat32Array()
	var ith := PackedInt32Array()
	for it: ItemState in sim.items:
		itf.append_array([it.center.x, it.center.y, it.angle, it.base.x, it.base.y, it.integrity,
			it.tension, it.free_end.x, it.free_end.y, float(it.dragging), float(it.delivered), float(it.lane), it.attached])
		ith.append(it.holders[0])
		ith.append(it.holders[1])
	var outfit_list := PackedStringArray()
	for i: int in sim.movers.size():
		outfit_list.append(Outfit.encode(SaveManager.data.outfit) if i == local_index else outfits.get(i, ""))
	var mo := PackedFloat32Array()
	for ms: MonsterSim in house.monsters:
		var b: MoverState = ms.body
		mo.append_array([float(ms.active), b.pos.x, b.pos.y, b.face, float(b.on_stairs), float(ms.mood), float(ms.seen), float(b.lane), float(ms.hunt_target), float(ms.suspect), ms.suspicion])
	return {
		"t": NetService.now(), "seats": seats, "m": mf, "mh": mh, "i": itf, "ih": ith,
		"mo": mo,
		"n": NoiseManager.level, "$": sim.money, "tl": house.time_left, "wd": house.wake_drop,
		"depart_ready": PackedInt32Array(house._departure_ready.keys()),
		"ev": house.house_events.pack() if house.house_events != null else PackedFloat32Array(),
		"rack": sim.rack.holders if sim.rack != null else PackedInt32Array(), "outfits": outfit_list,
	}


func _mover_floats(m: MoverState) -> PackedFloat32Array:
	return PackedFloat32Array([m.pos.x, m.pos.y, m.vel.x, m.vel.y, m.face, float(m.on_stairs), float(m.grounded), m.pace, float(m.lane), m.depth])


## Writes a mover sampled between two states; floats start at `at` in each array.
func _apply_mover(m: MoverState, a: PackedFloat32Array, b: PackedFloat32Array, k: float, at: int) -> void:
	m.prev_x = m.pos.x
	m.pos = Vector2(lerpf(a[at], b[at], k), lerpf(a[at + 1], b[at + 1], k))
	m.vel = Vector2(b[at + 2], b[at + 3])
	m.face = 1 if b[at + 4] >= 0.0 else -1
	m.on_stairs = b[at + 5] > 0.5
	m.grounded = b[at + 6] > 0.5
	m.pace = b[at + 7]
	if b.size() > at + 9:
		m.depth = lerpf(a[at + 9], b[at + 9], k)
	var lane: int = int(b[at + 8])
	if lane != m.lane:
		m.lane = lane
		m.lane_stamp = sim.tick


func _apply_snapshot(t: float) -> void:
	var s: Dictionary = _snaps.sample(t)
	if s.is_empty():
		return
	var a: Dictionary = s["a"]
	var b: Dictionary = s["b"]
	var k: float = s["k"]
	var latest: Dictionary = _snaps.latest()
	house._departure_ready.clear()
	for mover_id: int in latest.get("depart_ready", PackedInt32Array()):
		house._departure_ready[mover_id] = true

	# Drop-ins: the host seated someone new.
	var all_seats: PackedInt32Array = latest["seats"]
	while sim.movers.size() < all_seats.size():
		var added: MoverState = house.add_seat()
		added.simulated = false
		_take_seat(all_seats[added.id], added.id)

	# Gear on the van rack: the host decides who holds which tool.
	var rack: PackedInt32Array = latest.get("rack", PackedInt32Array())
	if sim.rack != null and rack.size() == sim.rack.holders.size() and rack != sim.rack.holders:
		sim.rack.holders = rack
		for m: MoverState in sim.movers:
			sim.apply_gear(m)
	# Remote movers: smoothed. Who holds what: from the newest snapshot.
	var mf_a: PackedFloat32Array = a["m"]
	var mf_b: PackedFloat32Array = b["m"]
	var mh: PackedInt32Array = latest["mh"]
	for i: int in sim.movers.size():
		var m: MoverState = sim.movers[i]
		if i != local_index and (i + 1) * MOVER_F <= mf_b.size() and (i + 1) * MOVER_F <= mf_a.size():
			_apply_mover(m, mf_a, mf_b, k, i * MOVER_F)
			m.stun = mf_b[i * MOVER_F + 10]
			m.present = mf_b[i * MOVER_F + 11] > 0.5
			m.emote = int(mf_b[i * MOVER_F + 12])
		# Hiding is the host's call, for our own mover too.
		if (i + 1) * MOVER_F <= mf_b.size():
			m.hide = int(latest["m"][i * MOVER_F + 13])
			# Health, down and dragging: the host's call too. Out cold, our own
			# mover goes where the host (a dragger) puts it.
			m.hp = latest["m"][i * MOVER_F + 14]
			m.down = latest["m"][i * MOVER_F + 15] > 0.5
			m.dragging = int(latest["m"][i * MOVER_F + 16])
			m.dragged_by = int(latest["m"][i * MOVER_F + 17])
			if i == local_index:
				m.simulated = not m.down
				if m.down and (i + 1) * MOVER_F <= mf_a.size():
					_apply_mover(m, mf_a, mf_b, k, i * MOVER_F)
		if i != local_index:
			var outfit_ids: PackedStringArray = latest.get("outfits", PackedStringArray())
			if i < outfit_ids.size() and not outfit_ids[i].is_empty() and outfits.get(i, "") != outfit_ids[i]:
				outfits[i] = outfit_ids[i]
				house.set_outfit(i, Outfit.decode(outfits[i]))
		var item_id: int = mh[i * 2]
		m.item = sim.items[item_id] if item_id >= 0 else null
		m.grip = mh[i * 2 + 1]

	var if_a: PackedFloat32Array = a["i"]
	var if_b: PackedFloat32Array = b["i"]
	var if_l: PackedFloat32Array = latest["i"]
	var ih: PackedInt32Array = latest["ih"]
	for j: int in sim.items.size():
		var it: ItemState = sim.items[j]
		it.holders[0] = ih[j * 2]
		it.holders[1] = ih[j * 2 + 1]
		var o: int = j * ITEM_F
		it.integrity = if_l[o + 5]
		it.delivered = if_l[o + 10] > 0.5
		it.attached = if_l[o + 12]
		if not sim.held_locally(it):
			it.lane = int(if_l[o + 11])
		if sim.held_locally(it):
			continue
		it.center = Vector2(lerpf(if_a[o], if_b[o], k), lerpf(if_a[o + 1], if_b[o + 1], k))
		it.angle = lerp_angle(if_a[o + 2], if_b[o + 2], k)
		it.base = Vector2(lerpf(if_a[o + 3], if_b[o + 3], k), lerpf(if_a[o + 4], if_b[o + 4], k))
		it.tension = if_b[o + 6]
		it.free_end = Vector2(lerpf(if_a[o + 7], if_b[o + 7], k), lerpf(if_a[o + 8], if_b[o + 8], k))
		it.dragging = if_b[o + 9] > 0.5

	var mo_a: PackedFloat32Array = a["mo"]
	var mo_b: PackedFloat32Array = b["mo"]
	for n: int in house.monsters.size():
		var o: int = n * MONSTER_F
		if o + MONSTER_F > mo_b.size() or o + MONSTER_F > mo_a.size():
			continue
		var ms: MonsterSim = house.monsters[n]
		ms.active = mo_b[o] > 0.5
		ms.body.pos = Vector2(lerpf(mo_a[o + 1], mo_b[o + 1], k), lerpf(mo_a[o + 2], mo_b[o + 2], k))
		ms.body.face = 1 if mo_b[o + 3] >= 0.0 else -1
		ms.body.on_stairs = mo_b[o + 4] > 0.5
		ms.mood = int(mo_b[o + 5]) as MonsterSim.Mood
		ms.seen = mo_b[o + 6] > 0.5
		ms.body.lane = int(mo_b[o + 7])
		ms.hunt_target = int(mo_b[o + 8])
		ms.suspect = int(mo_b[o + 9])
		ms.suspicion = mo_b[o + 10]

	if house.house_events != null:
		house.house_events.set_state(latest.get("ev", PackedFloat32Array()), sim)
	NoiseManager.set_level(latest["n"])
	sim.money = latest["$"]
	house.time_left = latest["tl"]
	house.wake_drop = float(latest.get("wd", house.wake_drop))
