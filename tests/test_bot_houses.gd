extends TestCase
## Bob in the real houses: called from the van, he reaches the player in every
## room (the owner saw him stuck at the entrance and in doorways).

const DT: float = 1.0 / 60.0

var balance: GameBalance = load("res://resources/balance.tres") as GameBalance


func test_bob_reaches_every_room() -> void:
	var catalog: Catalog = load("res://resources/catalog.tres") as Catalog
	var stuck: PackedStringArray = []
	for h: HouseData in catalog.houses:
		var l: HouseLayout = h.layout
		var centers: PackedVector2Array = l.room_centers()
		var lanes: PackedInt32Array = l.room_lanes()
		for k: int in centers.size() * 3:
			var r: int = k / 3
			# The centre and both ends of every room (by the walls, stairs, doors).
			var spot: Vector2 = centers[r]
			if k % 3 == 1:
				spot.x = l.rooms[r].x0 + 45.0
			elif k % 3 == 2:
				spot.x = l.rooms[r].x1 - 45.0
			var s: WalkSurfaces = l.build_surfaces()
			var sim := CarrySim.new(balance, s)
			sim.respawn_point = l.spawn_point()
			var nav := NavGraph.new(s)
			var player: MoverState = sim.add_mover(spot)
			player.lane = lanes[r]
			var body: MoverState = sim.add_mover(l.spawn_point())
			var bob := BotBrain.new(balance.bot, sim, nav, body, player, 7)
			var reached: bool = false
			var flips: int = 0
			var last: float = 0.0
			for i: int in roundi(40.0 / DT):
				if i % 120 == 0:
					bob.summon()
				bob.think(DT)
				sim.step(DT)
				if body.move != 0.0:
					if last != 0.0 and signf(body.move) != signf(last):
						flips += 1
					last = body.move
				if body.lane == player.lane and body.pos.distance_to(player.pos) < 160.0:
					reached = true
					break
			# Turning back and forth on the spot (at a stair foot) is a bug too.
			if flips > 6:
				stuck.append("%s/%s x%d: Bob jittered %d times" % [h.id, l.rooms[r].name, spot.x, flips])
			if not reached and player.grounded:
				stuck.append("%s/%s x%d: Bob at %s lane %d" % [h.id, l.rooms[r].name, spot.x, body.pos.round(), body.lane])
	assert_eq(stuck.size(), 0, "Bob got everywhere: %s" % "; ".join(stuck))


## Owner: carrying something down, Bob stayed at the front edge upstairs and
## never came to the stairs. In every house, down every flight.
func test_bob_carries_down_every_flight() -> void:
	var catalog: Catalog = load("res://resources/catalog.tres") as Catalog
	var sofa: ItemData = load("res://resources/items/sofa.tres") as ItemData
	var bad: PackedStringArray = []
	for h: HouseData in catalog.houses:
		var l: HouseLayout = h.layout
		for st: StairData in l.stairs:
			var dir: float = signf(st.x_top - st.x_bottom)
			var up_y: float = l.floor_y[st.storey + 1]
			var s: WalkSurfaces = l.build_surfaces()
			var sim := CarrySim.new(balance, s)
			sim.respawn_point = l.spawn_point()
			var nav := NavGraph.new(s)
			var player: MoverState = sim.add_mover(Vector2(st.x_top + dir * 70.0, up_y))
			player.lane = st.lane
			player.pace = balance.bot.pace
			var body: MoverState = sim.add_mover(Vector2(st.x_top + dir * 300.0, up_y))
			body.lane = st.lane
			var bob := BotBrain.new(balance.bot, sim, nav, body, player, 7)
			var it: ItemState = sim.add_item(sofa, Vector2(st.x_top + dir * 160.0, up_y))
			it.lane = st.lane
			var near: int = 0 if absf(sim.grip_pos(it, 0).x - st.x_top) < absf(sim.grip_pos(it, 1).x - st.x_top) else 1
			player.pos.x = sim.grip_pos(it, near).x
			player.prev_x = player.pos.x
			if not sim.try_grab(player):
				bad.append("%s: no grab" % h.id)
				continue
			for i: int in roundi(8.0 / DT):
				bob.think(DT)
				sim.step(DT)
			if it.holder_count() < 2:
				bad.append("%s stairs %d: Bob did not join (%s)" % [h.id, st.x_top, body.pos.round()])
				continue
			player.climb = true
			for i: int in roundi(2.0 / DT):
				bob.think(DT)
				sim.step(DT)
			player.climb = false
			player.move = -dir
			for i: int in roundi(20.0 / DT):
				bob.think(DT)
				sim.step(DT)
				if player.grounded and not player.on_stairs and absf(player.pos.y - l.floor_y[st.storey]) < 2.0:
					player.move = 0.0
			if player.pos.y < l.floor_y[st.storey] - 2.0:
				bad.append("%s stairs %d: the player did not get down (%s)" % [h.id, st.x_top, player.pos.round()])
			elif body.pos.y < up_y + 100.0 or it.holder_count() < 2:
				bad.append("%s stairs %d: Bob stayed up at %s depth %.2f, holders %d" % [h.id, st.x_top, body.pos.round(), body.depth, it.holder_count()])
	assert_eq(bad.size(), 0, "; ".join(bad))
