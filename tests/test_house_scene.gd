extends TestCase
## The family house scene: geometry builds from its Line2D nodes and every
## item of the house data rests on a floor inside the house.

const HOUSE: String = "res://resources/houses/family_house.tres"


func test_house_scene_geometry() -> void:
	var data: HouseData = load(HOUSE) as HouseData
	assert_true(data.scene != null, "house has a scene")
	if data.scene == null:
		return
	var root: Node2D = data.scene.instantiate() as Node2D
	var s: WalkSurfaces = House.build_surfaces(root)
	assert_eq(s.floor_count(), 2, "ground + upper floor")
	assert_eq(s.stairs_count(), 1, "one staircase")
	assert_eq(s.wall_count(), 3)
	for i: int in data.item_positions.size():
		var p: Vector2 = data.item_positions[i]
		var hit: WalkSurfaces.Hit = s.surface_at(p.x, p.y - 1.0)
		assert_true(hit != null and absf(hit.y - p.y) < 0.01, "item %d rests on a floor" % i)
	assert_true(House.lowest_floor_y(root) >= 0.0)
	root.free()
