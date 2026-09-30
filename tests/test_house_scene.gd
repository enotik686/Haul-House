extends TestCase
## House layouts: every house builds its sim surfaces, has 8-15 rooms, every
## item rests on a floor inside a room of its lane, and every room (and the
## van) can be reached on foot from the start through stairs and doorways.

const HOUSES: Array[String] = [
	"res://resources/houses/family_house.tres",
	"res://resources/houses/collector_attic.tres",
	"res://resources/houses/mansion.tres",
]


func test_layouts_build_and_connect() -> void:
	for path: String in HOUSES:
		var data: HouseData = load(path) as HouseData
		var l: HouseLayout = data.layout
		assert_true(l != null, "%s has a layout" % data.id)
		if l == null:
			continue
		assert_true(l.rooms.size() >= 8 and l.rooms.size() <= 15, "%s: 8-15 rooms, has %d" % [data.id, l.rooms.size()])
		assert_true(l.lanes() >= 2, "%s has rooms deeper in" % data.id)
		var s: WalkSurfaces = l.build_surfaces()
		assert_eq(s.stairs_count(), l.stairs.size())
		assert_eq(s.door_count(), l.doors.size())
		var nav := NavGraph.new(s)
		var start: Vector2 = l.spawn_point()
		for i: int in data.item_positions.size():
			var p: Vector2 = data.item_positions[i]
			var lane: int = data.item_lanes[i] if i < data.item_lanes.size() else 0
			var hit: WalkSurfaces.Hit = s.surface_at(p.x, p.y - 1.0, INF, lane)
			assert_true(hit != null and absf(hit.y - p.y) < 0.01, "%s: item %d rests on a floor" % [data.id, i])
			assert_true(l.room_at(p, lane) >= 0, "%s: item %d is in a room" % [data.id, i])
			assert_true(nav.distance(start, false, p, false, 0, lane) < INF, "%s: item %d can be reached" % [data.id, i])
		var centers: PackedVector2Array = l.room_centers()
		var lanes: PackedInt32Array = l.room_lanes()
		for i: int in centers.size():
			assert_true(nav.distance(start, false, centers[i], false, 0, lanes[i]) < INF,
				"%s: room %s can be reached" % [data.id, l.rooms[i].name])
		var van: Vector2 = l.delivery_zone().get_center()
		assert_true(nav.distance(start, false, Vector2(van.x, l.floor_y[0]), false, 0, 0) < INF, "%s: the van" % data.id)


func test_rooms_do_not_overlap() -> void:
	for path: String in HOUSES:
		var l: HouseLayout = (load(path) as HouseData).layout
		for i: int in l.rooms.size():
			for j: int in range(i + 1, l.rooms.size()):
				var a: RoomData = l.rooms[i]
				var b: RoomData = l.rooms[j]
				if a.lane == b.lane and a.storey == b.storey:
					assert_true(a.x1 <= b.x0 or b.x1 <= a.x0, "%s and %s overlap" % [a.name, b.name])


func test_room_lookup() -> void:
	var l: HouseLayout = (load(HOUSES[0]) as HouseData).layout
	var r: RoomData = l.rooms[1]
	var mid := Vector2((r.x0 + r.x1) * 0.5, l.floor_y[r.storey])
	assert_eq(l.room_at(mid, r.lane), 1)
	assert_eq(l.room_at(mid, r.lane + 5), -1, "no such lane")
	assert_eq(l.room_at(l.spawn_point(), 0), -1, "the yard is outside")


func test_rooms_adjacent() -> void:
	for path: String in HOUSES:
		var l: HouseLayout = (load(path) as HouseData).layout
		var pairs: int = 0
		for i: int in l.rooms.size():
			assert_true(not l.rooms_adjacent(i, i), "a room is not its own neighbour")
			for j: int in l.rooms.size():
				assert_eq(l.rooms_adjacent(i, j), l.rooms_adjacent(j, i), "%s: adjacency is mutual" % l.rooms[i].name)
				if l.rooms_adjacent(i, j):
					pairs += 1
					assert_eq(l.rooms[i].storey, l.rooms[j].storey, "neighbours share a storey")
		assert_true(pairs >= l.rooms.size(), "%s: rooms have neighbours (%d pairs)" % [path.get_file(), pairs / 2])
