class_name HouseGenerator
extends RefCounted
## Builds a house from a seed and a ThemeData (pure, deterministic: the host
## sends only the seed, every machine builds the same house). Two rows of
## rooms on 2-3 storeys, 8-15 rooms, a staircase per storey along the front
## row (alternating sides, like the hand-made houses), doorways into every back
## room, props, a throw window, loot and monsters from the theme. Every result
## is checked like the hand-made houses are in the tests (items, rooms and the
## van reachable on foot); a seed that fails tries the next one.

const TRIES: int = 30
const STAIR_RUN: float = 340.0
const STAIR_MARGIN: float = 140.0
const MIN_ROOM: float = 300.0
const MAX_ROOM: float = 700.0


## The neighbourhood used when nothing else is chosen.
const DEFAULT_THEME: String = "res://resources/themes/old_town.tres"


## How a house travels in net messages and clips: a hand-made one by its
## resource path, a generated one as "gen:<seed>:<theme path>".
static func ref(h: HouseData) -> String:
	if h.generated_seed < 0 or h.theme == null:
		return h.resource_path
	if h.daily_day >= 0:
		return "day:%d:%s" % [h.daily_day, h.theme.resource_path]
	return "gen:%d:%s" % [h.generated_seed, h.theme.resource_path]


## The house `ref` names (a generated one is rebuilt from its seed), or null.
static func from_ref(r: String) -> HouseData:
	if r.begins_with("day:"):
		var d: PackedStringArray = r.split(":", true, 2)
		if d.size() < 3 or not ResourceLoader.exists(d[2]):
			return null
		return daily(int(d[1]), load(d[2]) as ThemeData)
	if r.begins_with("gen:"):
		var parts: PackedStringArray = r.split(":", true, 2)
		if parts.size() < 3 or not ResourceLoader.exists(parts[2]):
			return null
		return house(int(parts[1]), load(parts[2]) as ThemeData)
	if r.is_empty() or not ResourceLoader.exists(r):
		return null
	return load(r) as HouseData


## The UTC day number of a unix time (a new house of the day at 00:00 UTC).
static func day_number(unix: float) -> int:
	return floori(unix / 86400.0)


## House of the day: the same house for everyone on that UTC day; it keeps a
## best score per day ("daily_<day>") and goes to the day's Steam leaderboard.
static func daily(day: int, theme: ThemeData) -> HouseData:
	var h: HouseData = house(day * 7919 + 101, theme)
	h.id = StringName("daily_%d" % day)
	h.daily_day = day
	return h


## A HouseData ready to play (scene, layout, items, monsters) for `seed`.
static func house(seed: int, theme: ThemeData) -> HouseData:
	var built: Dictionary = {}
	var used: int = seed
	for attempt: int in TRIES:
		used = seed + attempt
		built = _build(used, theme)
		if not built.is_empty() and valid(built["layout"], built["positions"], built["lanes"]):
			break
		built = {}
	var h := HouseData.new()
	h.id = StringName("gen_%d" % seed)
	h.generated_seed = seed
	h.theme = theme
	h.scene = load("res://scenes/house/house.tscn")
	if built.is_empty():
		return h
	var rng := RandomNumberGenerator.new()
	rng.seed = used * 7 + 3
	var layout: HouseLayout = built["layout"]
	h.display_name = "%s, %d" % [theme.street, 1 + absi(seed) % 97]
	h.layout = layout
	h.items.assign(built["items"])
	h.item_positions = built["positions"]
	h.item_lanes = built["lanes"]
	h.events.assign(theme.events)
	h.treasure = theme.treasure
	h.accent = theme.accents[rng.randi() % theme.accents.size()] if not theme.accents.is_empty() else h.accent
	h.ambience = theme.ambiences[rng.randi() % theme.ambiences.size()] if not theme.ambiences.is_empty() else &"wind"
	h.rule_text = "Незнакомый дом. Кто в нём живёт — узнаете ночью."
	h.shift_duration = 200.0 + 6.0 * layout.rooms.size()
	var pool: Array[MonsterData] = theme.monsters.duplicate()
	_shuffle(pool, rng)
	if not pool.is_empty():
		h.monster = pool[0]
		h.extra_monsters.assign(pool.slice(1))
	h.monster_count = 2 if layout.rooms.size() >= 11 else 1
	return h


## Reachability, as the house tests check it: every item, every room and the
## van can be walked to from the start.
static func valid(l: HouseLayout, positions: PackedVector2Array, lanes: PackedInt32Array) -> bool:
	if l.rooms.size() < 8 or l.rooms.size() > 15:
		return false
	var s: WalkSurfaces = l.build_surfaces()
	var nav := NavGraph.new(s)
	var start: Vector2 = l.spawn_point()
	for i: int in positions.size():
		var p: Vector2 = positions[i]
		var hit: WalkSurfaces.Hit = s.surface_at(p.x, p.y - 1.0, INF, lanes[i])
		if hit == null or absf(hit.y - p.y) > 0.01 or l.room_at(p, lanes[i]) < 0:
			return false
		if nav.distance(start, false, p, false, 0, lanes[i]) == INF:
			return false
	var centers: PackedVector2Array = l.room_centers()
	var room_lanes: PackedInt32Array = l.room_lanes()
	for i: int in centers.size():
		if nav.distance(start, false, centers[i], false, 0, room_lanes[i]) == INF:
			return false
	var van: Vector2 = l.delivery_zone().get_center()
	return nav.distance(start, false, Vector2(van.x, l.floor_y[0]), false, 0, 0) != INF


## {layout, items, positions, lanes} or {} when this seed cannot make one.
static func _build(seed: int, theme: ThemeData) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var l := HouseLayout.new()
	var storeys: int = rng.randi_range(2, 3)
	var width: float = 100.0 * (rng.randi_range(11, 14) if storeys == 3 else rng.randi_range(12, 20))
	l.floor_y = PackedFloat32Array([0.0, -280.0, -540.0].slice(0, storeys))
	l.top_height = 230.0 if storeys == 3 else 280.0
	if not theme.facades.is_empty():
		l.facade_color = theme.facades[rng.randi() % theme.facades.size()]
	if not theme.roofs.is_empty():
		l.roof_color = theme.roofs[rng.randi() % theme.roofs.size()]
	# Staircases: storey s goes up along the front row, even ones on the left
	# (top on the right of the hole), odd ones on the right.
	var stair_spans: Array[Vector2] = []
	for s: int in storeys - 1:
		var st := StairData.new()
		st.lane = 0
		st.storey = s
		# Room to walk up to the foot (and press W) between it and the outer wall.
		st.x_bottom = STAIR_MARGIN if s % 2 == 0 else width - STAIR_MARGIN
		st.x_top = STAIR_MARGIN + STAIR_RUN if s % 2 == 0 else width - STAIR_MARGIN - STAIR_RUN
		l.stairs.append(st)
		stair_spans.append(Vector2(minf(st.x_bottom, st.x_top), maxf(st.x_bottom, st.x_top)))
	# Rooms: each row split into rooms 300-700 wide. The front room a staircase
	# arrives in is wide enough to keep floor beside the stairwell.
	var names_used: Dictionary = {}
	for s: int in storeys:
		for lane: int in 2:
			# Back rows get bigger rooms (fewer doors to fit, 8-15 rooms in all).
			var cuts: Array[float] = _split(rng, width, MAX_ROOM if lane == 0 else MAX_ROOM + 400.0)
			# No room wall across a flight (a climber would vanish behind it), and
			# the front room over a stairwell (open from the outer wall to the
			# stair top) keeps some floor: no cut inside the stairs + 120.
			var flights: Array[int] = []
			if lane == 0 and s > 0:
				flights.append(s - 1)
			if lane == 0 and s < storeys - 1:
				flights.append(s)
			var well: float = STAIR_MARGIN + STAIR_RUN + 120.0
			for f: int in flights:
				if f % 2 == 0:
					while cuts.size() > 2 and cuts[1] < well:
						cuts.remove_at(1)
				else:
					while cuts.size() > 2 and cuts[cuts.size() - 2] > width - well:
						cuts.remove_at(cuts.size() - 2)
			for k: int in cuts.size() - 1:
				var r := RoomData.new()
				r.lane = lane
				r.storey = s
				r.x0 = cuts[k]
				r.x1 = cuts[k + 1]
				r.name = _room_name(rng, theme, s, lane, storeys, k, names_used)
				_dress(rng, theme, r)
				l.rooms.append(r)
	if l.rooms.size() < 8 or l.rooms.size() > 15:
		return {}
	# Doorways: one into every back room, away from stairs and stairwells.
	for r: RoomData in l.rooms:
		if r.lane != 1:
			continue
		var x: float = _door_x(rng, r, stair_spans, r.storey)
		if is_nan(x):
			return {}
		var d := DoorData.new()
		d.lane = 0
		d.storey = r.storey
		d.x = x
		l.doors.append(d)
	# A throw window: the top storey's van side when the stairs arrive on the
	# far side, else the far side of the first floor (with a back door).
	if storeys == 3:
		l.throw_windows = PackedInt32Array([2])
	else:
		l.throw_windows_right = PackedInt32Array([1])
	var yard := PackedStringArray()
	for k: int in rng.randi_range(4, 6):
		var prop: String = theme.yard_props[rng.randi() % theme.yard_props.size()] if not theme.yard_props.is_empty() else "tree_oak_dark"
		var x: float = rng.randf_range(-1300.0, -200.0) if k % 2 == 0 else width + rng.randf_range(150.0, 800.0)
		yard.append("%s@%d" % [prop, roundi(x)])
	l.yard_props = yard
	# Loot.
	var items: Array[ItemData] = []
	var positions := PackedVector2Array()
	var lanes := PackedInt32Array()
	var count: int = clampi(roundi(l.rooms.size() * 0.8), 6, 12)
	var picks: Array[ItemData] = []
	if theme.cushion_item != null:
		picks.append(theme.cushion_item)
	while picks.size() < count and not theme.items.is_empty():
		picks.append(_weighted(rng, theme))
	for d: ItemData in picks:
		var spot: Array = _item_spot(rng, l, d, stair_spans, positions, lanes)
		if spot.is_empty():
			continue
		items.append(d)
		positions.append(spot[0])
		lanes.append(spot[1])
	if items.size() < 5:
		return {}
	return {"layout": l, "items": items, "positions": positions, "lanes": lanes}


## Cut points 0..width into rooms MIN_ROOM..MAX_ROOM wide (the last absorbs the rest).
static func _split(rng: RandomNumberGenerator, width: float, max_room: float = MAX_ROOM) -> Array[float]:
	var cuts: Array[float] = [0.0]
	var x: float = 0.0
	while width - x > max_room:
		var w: float = 100.0 * rng.randi_range(4, roundi(max_room / 100.0))
		if width - x - w < MIN_ROOM:
			w = width - x - MIN_ROOM
		x += w
		cuts.append(x)
	cuts.append(width)
	return cuts


static func _room_name(rng: RandomNumberGenerator, theme: ThemeData, storey: int, lane: int, storeys: int, k: int, used: Dictionary) -> String:
	if storey == 0 and lane == 0 and k == 0:
		return theme.entry_room
	var pool: PackedStringArray = theme.ground_rooms
	if storey == 0 and lane == 1:
		pool = theme.back_rooms
	elif storey > 0:
		pool = theme.top_rooms if storey == storeys - 1 and storeys == 3 else theme.upper_rooms
	for attempt: int in 8:
		var n: String = pool[rng.randi() % pool.size()] if not pool.is_empty() else "Комната"
		if not used.has(n) or attempt == 7:
			used[n] = true
			return n
	return "Комната"


## Wallpaper, colours, floor, window and props for a room.
static func _dress(rng: RandomNumberGenerator, theme: ThemeData, r: RoomData) -> void:
	r.wallpaper = theme.wallpapers[rng.randi() % theme.wallpapers.size()]
	var pairs: int = theme.palette.size() / 2
	if pairs > 0:
		var p: int = rng.randi() % pairs
		r.wall_color = theme.palette[p * 2]
		r.accent = theme.palette[p * 2 + 1]
	r.floor_style = theme.floors[rng.randi() % theme.floors.size()]
	if r.name in ["Ванная", "Кухня", "Прачечная", "Оранжерея", "Часовня"]:
		r.floor_style = &"tiles"
		r.wallpaper = &"tiles" if r.name != "Часовня" else &"plain"
	# Back rooms look out at the night.
	r.window_at = rng.randf_range(0.3, 0.7) if r.lane == 1 else -1.0
	var props: PackedStringArray = theme.room_props.get(r.name, theme.default_props)
	var out := PackedStringArray()
	for spec: String in props:
		var parts: PackedStringArray = spec.split("@")
		if parts.size() > 1 and float(parts[1]) < (r.x1 - r.x0) - 90.0:
			out.append(spec)
	r.props = out


## A doorway x in a back room, clear of the stairs of this storey and the
## stairwell of the one below; NAN when there is no room for one.
static func _door_x(rng: RandomNumberGenerator, r: RoomData, stair_spans: Array[Vector2], storey: int) -> float:
	for attempt: int in 12:
		var x: float = rng.randf_range(r.x0 + 70.0, r.x1 - 70.0)
		var clear: bool = true
		for s: int in stair_spans.size():
			if s != storey and s != storey - 1:
				continue
			var span: Vector2 = stair_spans[s]
			if x >= span.x - 80.0 and x <= span.y + 80.0:
				clear = false
		if clear:
			return x
	# Unlucky draws: scan the room for any clear spot.
	var sx: float = r.x0 + 70.0
	while sx <= r.x1 - 70.0:
		var ok: bool = true
		for s: int in stair_spans.size():
			if (s == storey or s == storey - 1) and sx >= stair_spans[s].x - 80.0 and sx <= stair_spans[s].y + 80.0:
				ok = false
		if ok:
			return sx
		sx += 10.0
	return NAN


static func _weighted(rng: RandomNumberGenerator, theme: ThemeData) -> ItemData:
	var total: float = 0.0
	for i: int in theme.items.size():
		total += theme.item_weights[i] if i < theme.item_weights.size() else 1.0
	var pick: float = rng.randf() * total
	for i: int in theme.items.size():
		pick -= theme.item_weights[i] if i < theme.item_weights.size() else 1.0
		if pick <= 0.0:
			return theme.items[i]
	return theme.items[theme.items.size() - 1]


## [floor point, lane] for an item: in a room, on real floor, off the stairs,
## not on top of another item; [] when no spot was found.
static func _item_spot(rng: RandomNumberGenerator, l: HouseLayout, d: ItemData, stair_spans: Array[Vector2],
		taken: PackedVector2Array, taken_lanes: PackedInt32Array) -> Array:
	for attempt: int in 25:
		var r: RoomData = l.rooms[rng.randi() % l.rooms.size()]
		if r.storey == 0 and r.lane == 0 and r.x0 == 0.0:
			continue # the entry hall stays clear
		var half: float = d.length * 0.5 + 20.0
		if r.x1 - r.x0 < half * 2.0 + 20.0:
			continue
		var x: float = rng.randf_range(r.x0 + half, r.x1 - half)
		var on_floor: bool = false
		for span: Vector2 in l.floor_spans(r.storey, r.lane):
			if x - half > span.x and x + half < span.y:
				on_floor = true
		if not on_floor:
			continue
		var clear: bool = true
		for s: int in stair_spans.size():
			if r.lane == 0 and (s == r.storey or s == r.storey - 1):
				var span: Vector2 = stair_spans[s]
				if x + half > span.x and x - half < span.y:
					clear = false
		for i: int in taken.size():
			if taken_lanes[i] == r.lane and absf(taken[i].y - l.floor_y[r.storey]) < 1.0 and absf(taken[i].x - x) < half + 60.0:
				clear = false
		if clear:
			return [Vector2(roundf(x), l.floor_y[r.storey]), r.lane]
	return []


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i: int in range(list.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Variant = list[i]
		list[i] = list[j]
		list[j] = t
