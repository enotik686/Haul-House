extends SceneTree
## Dev tool: writes the house layouts (resources/houses/layouts/*.tres) and
## places each house's items in its rooms. Layouts are data; this script only
## saves typing. Re-run after editing, then check the houses in the game.
##   godot --headless --path . -s res://tools/gen_houses.gd

const OUT: String = "res://resources/houses/layouts/"

# Wallpaper colors (wall, accent).
const GREEN := [Color(0.36, 0.45, 0.36), Color(0.29, 0.37, 0.3)]
const ROSE := [Color(0.55, 0.36, 0.38), Color(0.45, 0.28, 0.31)]
const BLUE := [Color(0.33, 0.4, 0.55), Color(0.27, 0.33, 0.47)]
const OCHRE := [Color(0.62, 0.5, 0.3), Color(0.52, 0.41, 0.24)]
const TEAL := [Color(0.27, 0.46, 0.47), Color(0.21, 0.38, 0.39)]
const PLUM := [Color(0.42, 0.3, 0.45), Color(0.34, 0.24, 0.37)]
const WHITE := [Color(0.78, 0.8, 0.78), Color(0.66, 0.7, 0.72)]
const WOOD := [Color(0.45, 0.32, 0.22), Color(0.36, 0.25, 0.17)]
const GREY := [Color(0.42, 0.42, 0.45), Color(0.34, 0.34, 0.37)]
const RED := [Color(0.5, 0.2, 0.2), Color(0.4, 0.15, 0.16)]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	_family()
	_attic()
	_mansion()
	# Early Access houses cut from the generator with fixed seeds (then kept as
	# ordinary hand-made houses: their own id, name, rule and week).
	_from_seed("elm_street", "Дом на Вязовой", 5150, "res://resources/themes/suburb.tres", 4, "Пастельный домик с садом. Внутри кто-то не спит.", ["fiddler", "mimic"])
	_from_seed("linden_corner", "Угловой на Липовой", 90210, "res://resources/themes/old_town.tres", 5, "Старый угловой дом. Никто не помнит, кто там жил.", ["shadow", "maid"])
	quit()


func _from_seed(id: String, name: String, seed: int, theme_path: String, week: int, rule: String, monsters: Array[String]) -> void:
	var h: HouseData = HouseGenerator.house(seed, load(theme_path) as ThemeData)
	assert(h.layout != null, "seed %d made no house" % seed)
	h.id = StringName(id)
	h.monster = load("res://resources/monsters/%s.tres" % monsters[0]) as MonsterData
	h.extra_monsters.clear()
	for m: String in monsters.slice(1):
		h.extra_monsters.append(load("res://resources/monsters/%s.tres" % m) as MonsterData)
	h.monster_count = monsters.size()
	h.display_name = name
	h.rule_text = rule
	h.min_week = week
	h.generated_seed = -1
	h.theme = null
	var layout_path: String = OUT + id + ".tres"
	ResourceSaver.save(h.layout, layout_path)
	h.layout = load(layout_path) as HouseLayout
	var path: String = "res://resources/houses/%s.tres" % id
	ResourceSaver.save(h, path)
	print("%s: %d rooms, %d items, monsters %s + %d" % [path, h.layout.rooms.size(), h.items.size(), h.monster.id, h.extra_monsters.size()])


func _room(l: HouseLayout, name: String, lane: int, storey: int, x0: float, x1: float,
		paper: StringName, colors: Array, floor_kind: StringName, props: Array, window: float = -1.0,
		lamp: Color = Color(1.0, 0.78, 0.5)) -> void:
	var r := RoomData.new()
	r.name = name
	r.lane = lane
	r.storey = storey
	r.x0 = x0
	r.x1 = x1
	r.wallpaper = paper
	r.wall_color = colors[0]
	r.accent = colors[1]
	r.floor_style = floor_kind
	r.window_at = window
	r.lamp = lamp
	r.props = PackedStringArray(props)
	l.rooms.append(r)


func _stairs(l: HouseLayout, lane: int, storey: int, x_bottom: float, x_top: float) -> void:
	var s := StairData.new()
	s.lane = lane
	s.storey = storey
	s.x_bottom = x_bottom
	s.x_top = x_top
	l.stairs.append(s)


func _door(l: HouseLayout, lane: int, storey: int, x: float) -> void:
	var d := DoorData.new()
	d.lane = lane
	d.storey = storey
	d.x = x
	l.doors.append(d)


## Puts the house's items (same order as HouseData.items) at [x, storey, lane].
func _place(house_path: String, l: HouseLayout, layout_path: String, spots: Array) -> void:
	var h: HouseData = load(house_path) as HouseData
	assert(spots.size() == h.items.size(), "%s: %d spots for %d items" % [house_path, spots.size(), h.items.size()])
	var pos := PackedVector2Array()
	var lanes := PackedInt32Array()
	for s: Array in spots:
		pos.append(Vector2(s[0], l.floor_y[s[1]]))
		lanes.append(s[2])
	ResourceSaver.save(l, layout_path)
	h.layout = load(layout_path) as HouseLayout
	h.item_positions = pos
	h.item_lanes = lanes
	h.scene = load("res://scenes/house/house.tscn") as PackedScene
	ResourceSaver.save(h, house_path)
	print("%s: %d rooms, %d items" % [house_path, l.rooms.size(), spots.size()])


# --- An ordinary family: 2 storeys x 2 rows, 10 rooms ---------------------------


func _family() -> void:
	var l := HouseLayout.new()
	l.floor_y = PackedFloat32Array([0.0, -280.0])
	l.facade_color = Color(0.62, 0.9, 0.75)
	l.roof_color = Color(0.85, 0.35, 0.3)
	l.yard_props = PackedStringArray(["tree_oak_dark@-900", "plant_bushLarge@-160", "fence_simple@-1250", "grass_large@-700", "tree_simple_dark@1560", "plant_bush@1480"])
	# A window upstairs on the far side (and a back door below, to come back in).
	l.throw_windows_right = PackedInt32Array([1])
	# Ground, front row: hall with the stairs, living room, kitchen.
	_room(l, "Прихожая", 0, 0, 0, 320, &"stripes", GREEN, &"planks", ["coatRackStanding@40", "rugDoormat@150"])
	_room(l, "Гостиная", 0, 0, 320, 880, &"damask", ROSE, &"worn", ["bookcaseOpen@30", "lampRoundFloor@200", "rugRectangle@260", "pottedPlant@520"], 0.55)
	_room(l, "Кухня", 0, 0, 880, 1400, &"tiles", WHITE, &"tiles", ["kitchenCabinet@20", "kitchenStove@90", "kitchenSink@160", "kitchenCabinetUpper@20", "kitchenFridge@450"], 0.5)
	# Ground, back row: pantry, dining room, bathroom.
	_room(l, "Кладовка", 1, 0, 0, 420, &"wood", WOOD, &"planks", ["cardboardBoxOpen@30", "bookcaseOpenLow@150", "cardboardBoxClosed@320"])
	_room(l, "Столовая", 1, 0, 420, 960, &"checks", OCHRE, &"worn", ["tableCloth@200", "chair@170", "chair@330", "lampSquareFloor@480"], 0.3)
	_room(l, "Ванная", 1, 0, 960, 1400, &"tiles", TEAL, &"tiles", ["bathtub@30", "toilet@300", "bathroomSink@380", "bathroomMirror@380"])
	# First floor, front row: kids' room, bedroom, study.
	_room(l, "Детская", 0, 1, 0, 460, &"checks", BLUE, &"planks", ["bedBunk@300", "bear@120", "rugRounded@180"], 0.7)
	_room(l, "Спальня", 0, 1, 460, 1000, &"damask", PLUM, &"worn", ["bedSingle@40", "cabinetBed@200", "lampRoundTable@200", "rugRound@330"], 0.6)
	_room(l, "Кабинет", 0, 1, 1000, 1400, &"stripes", GREEN, &"planks", ["desk@60", "chairDesk@100", "computerScreen@80", "bookcaseClosedWide@260"])
	# First floor, back row: dressing room and the playroom.
	_room(l, "Гардеробная", 1, 1, 0, 560, &"plain", GREY, &"planks", ["coatRack@60", "bookcaseClosed@420"])
	_room(l, "Игровая", 1, 1, 560, 1400, &"stripes", OCHRE, &"worn", ["rugRounded@200", "bear@300", "speaker@600", "loungeChair@680"], 0.5)
	_stairs(l, 0, 0, 40, 380)
	for x: float in [700.0, 1180.0]:
		_door(l, 0, 0, x)
	for x: float in [490.0, 760.0, 1200.0]:
		_door(l, 0, 1, x)
	# box, piano, sofa, wardrobe, box, mattress
	_place("res://resources/houses/family_house.tres", l, OUT + "family_house.tres", [
		[250.0, 0, 1], [760.0, 1, 1], [620.0, 0, 0], [180.0, 1, 1], [1250.0, 1, 0], [700.0, 1, 0],
	])


# --- The collector's attic: steep stairs, 3 storeys, 9 rooms --------------------


func _attic() -> void:
	var l := HouseLayout.new()
	l.floor_y = PackedFloat32Array([0.0, -250.0, -470.0])
	l.top_height = 200.0
	l.facade_color = Color(1.0, 0.85, 0.4)
	l.roof_color = Color(0.24, 0.62, 0.6)
	l.yard_props = PackedStringArray(["tree_pineTallA@-1000", "rock_largeA@-700", "stump_old@-260", "tree_thin_dark@1250", "mushroom_tanGroup@-420"])
	# A window in the attic's outer wall: three storeys down to the yard.
	l.throw_windows = PackedInt32Array([2])
	_room(l, "Прихожая", 0, 0, 0, 380, &"wood", WOOD, &"planks", ["coatRackStanding@30", "rugDoormat@170"])
	_room(l, "Гостиная", 0, 0, 380, 1100, &"damask", RED, &"worn", ["loungeSofa@40", "lampSquareFloor@260", "bookcaseClosedWide@480"], 0.4)
	_room(l, "Мастерская", 1, 0, 0, 1100, &"plain", GREY, &"planks", ["desk@80", "cardboardBoxOpen@300", "bookcaseOpen@700", "cardboardBoxClosed@950"], 0.5)
	_room(l, "Библиотека", 0, 1, 0, 560, &"stripes", GREEN, &"worn", ["bookcaseClosedWide@30", "bookcaseClosedWide@150", "loungeChair@380"])
	_room(l, "Кабинет", 0, 1, 560, 1100, &"damask", PLUM, &"planks", ["desk@60", "chairDesk@120", "lampRoundFloor@330"], 0.5)
	_room(l, "Коллекция", 1, 1, 0, 1100, &"checks", OCHRE, &"worn", ["bookcaseOpen@60", "pottedPlant@300", "bookcaseOpenLow@520", "bookcaseOpen@800"], 0.6)
	_room(l, "Чердак", 0, 2, 0, 600, &"wood", WOOD, &"planks", ["cardboardBoxClosed@60", "cardboardBoxOpen@150", "trashcan@400"], 0.5, Color(0.8, 0.85, 1.0))
	_room(l, "Кладовая", 0, 2, 600, 1100, &"wood", WOOD, &"planks", ["cardboardBoxClosed@80", "coatRack@300"])
	_room(l, "Тайник", 1, 2, 0, 1100, &"plain", GREY, &"planks", ["cardboardBoxOpen@200", "bear@500", "cardboardBoxClosed@800"], -1.0, Color(0.7, 0.6, 1.0))
	# Steep stairs: 250 up over 230 across, 220 up over 200.
	_stairs(l, 0, 0, 60, 290)
	_stairs(l, 0, 1, 1020, 820)
	for x: float in [450.0, 850.0]:
		_door(l, 0, 0, x)
	for x: float in [400.0, 700.0]:
		_door(l, 0, 1, x)
	_door(l, 0, 2, 300)
	# box, lamp, portrait, tv, aquarium, clock, chair, box, mattress, cursed doll, cat
	_place("res://resources/houses/collector_attic.tres", l, OUT + "collector_attic.tres", [
		[600.0, 0, 1], [900.0, 0, 0], [300.0, 1, 1], [800.0, 1, 0], [650.0, 1, 1], [420.0, 2, 0], [900.0, 2, 1], [300.0, 2, 1], [180.0, 2, 0], [600.0, 2, 1], [450.0, 1, 1],
	])


# --- The mansion with a greenhouse: 3 storeys, 2 staircases, 14 rooms -----------


func _mansion() -> void:
	var l := HouseLayout.new()
	l.floor_y = PackedFloat32Array([0.0, -280.0, -540.0])
	l.top_height = 240.0
	l.facade_color = Color(1.0, 0.69, 0.62)
	l.roof_color = Color(0.3, 0.33, 0.6)
	l.van_gap = 480.0
	l.yard_props = PackedStringArray(["tree_fat_darkh@-1100", "tree_pineRoundA@-820", "fence_planks@-300", "flower_purpleA@-200", "flower_redA@-230", "tree_default_dark@2150", "plant_bushLarge@2080"])
	# A window in the loft's outer wall, three storeys up.
	l.throw_windows = PackedInt32Array([2])
	_room(l, "Холл", 0, 0, 0, 420, &"damask", RED, &"tiles", ["coatRackStanding@30", "rugRectangle@160", "pottedPlant@360"])
	_room(l, "Гостиная", 0, 0, 420, 1100, &"stripes", GREEN, &"worn", ["loungeDesignSofa@60", "lampRoundFloor@300", "bookcaseClosedWide@420", "rugRound@520"], 0.5)
	_room(l, "Кухня", 0, 0, 1100, 1500, &"tiles", WHITE, &"tiles", ["kitchenCabinet@20", "kitchenStove@90", "kitchenSink@160", "kitchenCabinetUpper@90"])
	_room(l, "Оранжерея", 0, 0, 1500, 2000, &"plain", TEAL, &"tiles", ["pottedPlant@40", "plantSmall1@140", "pottedPlant@250", "plantSmall3@330", "pottedPlant@430"], 0.5, Color(0.7, 1.0, 0.8))
	_room(l, "Бальный зал", 1, 0, 0, 1100, &"damask", OCHRE, &"worn", ["speaker@60", "lampSquareFloor@300", "rugRectangle@500", "lampSquareFloor@900"], 0.5)
	_room(l, "Столовая", 1, 0, 1100, 2000, &"checks", ROSE, &"worn", ["tableCloth@250", "chair@220", "chair@380", "tableCloth@560", "chair@700"], 0.4)
	_room(l, "Спальня хозяйки", 0, 1, 0, 700, &"damask", PLUM, &"worn", ["bedDouble@60", "cabinetBedDrawer@230", "lampRoundTable@230", "rugRound@420"], 0.6)
	_room(l, "Гардеробная", 0, 1, 700, 1150, &"stripes", ROSE, &"planks", ["coatRack@40", "bookcaseClosed@300"])
	_room(l, "Кабинет", 0, 1, 1150, 2000, &"stripes", BLUE, &"planks", ["desk@80", "chairDesk@140", "bookcaseClosedWide@400", "computerScreen@100"], 0.5)
	_room(l, "Детская", 1, 1, 0, 800, &"checks", BLUE, &"planks", ["bedBunk@80", "bear@300", "rugRounded@450"], 0.5)
	_room(l, "Ванная", 1, 1, 800, 1300, &"tiles", TEAL, &"tiles", ["bathtub@30", "toilet@320", "bathroomSink@400"])
	_room(l, "Гостевая", 1, 1, 1300, 2000, &"stripes", GREEN, &"worn", ["bedSingle@60", "lampRoundTable@260", "sideTable@260"], 0.5)
	_room(l, "Мансарда", 0, 2, 0, 1000, &"wood", WOOD, &"planks", ["cardboardBoxClosed@50", "cardboardBoxOpen@200", "trashcan@700"], 0.5, Color(0.8, 0.85, 1.0))
	_room(l, "Часовня", 0, 2, 1000, 2000, &"plain", GREY, &"tiles", ["bench@100", "bench@350", "lampSquareFloor@700"], 0.5, Color(1.0, 0.6, 0.4))
	_stairs(l, 0, 0, 40, 380)
	_stairs(l, 0, 1, 1960, 1640)
	for x: float in [500.0, 800.0, 1300.0, 1800.0]:
		_door(l, 0, 0, x)
	for x: float in [520.0, 1000.0, 1500.0]:
		_door(l, 0, 1, x)
	# piano, sofa, fridge, box, dresser, tv, clock, chair, bed, wardrobe, lamp, mattress,
	# grand piano, chandelier, bathtub, cat
	_place("res://resources/houses/mansion.tres", l, OUT + "mansion.tres", [
		[650.0, 0, 1], [750.0, 0, 0], [1350.0, 0, 0], [250.0, 0, 0], [1600.0, 1, 1], [1700.0, 0, 1],
		[1500.0, 1, 0], [300.0, 2, 0], [620.0, 1, 0], [960.0, 1, 0], [1500.0, 2, 0], [600.0, 2, 0],
		[1400.0, 0, 1], [300.0, 0, 1], [1000.0, 1, 1], [1450.0, 1, 1],
	])
