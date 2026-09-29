extends TestCase
## Network building blocks that run without a network: the jitter buffer and
## a client-side CarrySim without authority.

const DT: float = 1.0 / 60.0

var balance: GameBalance = load("res://resources/balance.tres") as GameBalance
var sofa: ItemData = load("res://resources/items/sofa.tres") as ItemData


func test_buffer_interpolates_behind_newest() -> void:
	var b := SnapshotBuffer.new()
	b.delay = 0.1
	# Remote clock starts at 1000, local at 5; one-way latency 0.15 s.
	for i: int in 10:
		var rt: float = 1000.0 + i / 30.0
		b.push(rt, 5.0 + 0.15 + i / 30.0, {"x": float(i) * 10.0})
	assert_near(b.offset, 5.15 - 1000.0, 0.0001, "clock offset from the fastest packet")
	# Local time of the last arrival, rendered 0.1 s back = remote 1000.2.
	var s: Dictionary = b.sample(5.15 + 9.0 / 30.0)
	var x: float = lerpf(s["a"]["x"], s["b"]["x"], s["k"])
	assert_near(x, 60.0, 0.01, "0.1 s behind the newest (i = 6)")


func test_buffer_smooths_jitter() -> void:
	# Packets sent evenly but arriving with +-40 ms jitter: sampled positions
	# must still advance evenly.
	var b := SnapshotBuffer.new()
	b.delay = 0.1
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var arrivals: Array = []
	for i: int in 120:
		var rt: float = i / 30.0
		arrivals.append([rt + 0.15 + rng.randf_range(0.0, 0.08), rt, {"x": rt * 100.0}])
	arrivals.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var prev: float = NAN
	var prev_step: float = NAN
	var worst: float = 0.0
	var ai: int = 0
	var t: float = 0.5
	while t < 3.5:
		while ai < arrivals.size() and arrivals[ai][0] <= t:
			b.push(arrivals[ai][1], arrivals[ai][0], arrivals[ai][2])
			ai += 1
		var s: Dictionary = b.sample(t)
		if not s.is_empty():
			var x: float = lerpf(s["a"]["x"], s["b"]["x"], s["k"])
			if not is_nan(prev):
				var step: float = x - prev
				if not is_nan(prev_step):
					worst = maxf(worst, absf(step - prev_step))
				prev_step = step
			prev = x
		t += DT
	assert_true(worst < 0.5, "even steps despite jitter, worst change %f px" % worst)


func test_buffer_ignores_duplicates_and_reorders() -> void:
	var b := SnapshotBuffer.new()
	b.push(2.0, 2.1, {"x": 2.0})
	b.push(1.0, 2.2, {"x": 1.0})
	b.push(2.0, 2.3, {"x": 99.0})
	assert_eq(b.latest()["x"], 2.0, "newest by remote time, duplicate dropped")


func _client_world() -> Array:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-700, 0), Vector2(1600, 0))
	var sim := CarrySim.new(balance, s)
	sim.authority = false
	var local: MoverState = sim.add_mover(Vector2(0, 0))
	var remote: MoverState = sim.add_mover(Vector2(-300, 0))
	remote.simulated = false
	return [sim, local, remote]


func test_client_requests_grabs_and_is_silent() -> void:
	var w: Array = _client_world()
	var sim: CarrySim = w[0]
	var local: MoverState = w[1]
	var it: ItemState = sim.add_item(sofa, Vector2(40, 0))
	local.grab = true
	sim.step(DT)
	assert_true(local.item == null and not it.is_held(), "no local grab without authority")
	assert_eq(sim.events.size(), 1)
	assert_eq(sim.events[0]["type"], &"grab_request")


func test_client_poses_item_it_holds() -> void:
	var w: Array = _client_world()
	var sim: CarrySim = w[0]
	var local: MoverState = w[1]
	var it: ItemState = sim.add_item(sofa, Vector2(60, 0))
	# The host granted the grab (as a snapshot would say).
	it.holders[1] = local.id
	local.item = it
	local.grip = 1
	local.move = 1.0
	for i: int in 30:
		sim.step(DT)
		for e: Dictionary in sim.events:
			assert_true(e["type"] != &"noise", "clients never make noise")
	assert_true(it.dragging, "dragged locally")
	assert_true(sim.hand(local).distance_to(it.free_end) <= sofa.ideal_grip_spacing(balance) + 0.01)
	# An item nobody here holds is left to snapshots.
	var other: ItemState = sim.add_item(sofa, Vector2(500, -100))
	other.grounded = false
	sim.step(DT)
	assert_near(other.base.y, -100.0, 0.001, "no local physics for remote items")


func test_host_grab_requests_are_idempotent() -> void:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-700, 0), Vector2(1600, 0))
	var sim := CarrySim.new(balance, s)
	var client: MoverState = sim.add_mover(Vector2(0, 0))
	var it: ItemState = sim.add_item(sofa, Vector2(0, 0))
	client.pos.x = sim.grip_pos(it, 0).x
	# The same "grab" request arrives three times (resent while in flight).
	for i: int in 3:
		sim.request_grab(client, true)
	assert_true(client.item == it, "still holding after repeated grab requests")
	sim.request_grab(client, false)
	sim.request_grab(client, false)
	assert_true(client.item == null and not it.is_held(), "released once")
