extends TestCase
## Throw windows: things go out of an upper window into the yard; a fall
## breaks them, a mattress underneath saves them, a rope lowers them whole.

const DT: float = 1.0 / 60.0
const WALL_X: float = 0.0
const UP: float = -280.0

var balance: GameBalance = load("res://resources/balance.tres") as GameBalance
var box: ItemData = load("res://resources/items/box.tres") as ItemData
var mattress: ItemData = load("res://resources/items/mattress.tres") as ItemData
var rope: ToolData = load("res://resources/tools/rope.tres") as ToolData


## A yard at y 0 left of the house, an upper floor at -280 with a throw
## window in its outer wall at x 0 (only the wall above the window blocks).
func _world() -> CarrySim:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-800, 0), Vector2(800, 0))
	s.add_floor(Vector2(WALL_X, UP), Vector2(800, UP))
	s.add_wall(WALL_X, UP - 280.0, UP - HouseLayout.WINDOW_H)
	s.add_wall(WALL_X, UP - HouseLayout.SILL_H, UP + 10.0)
	s.add_window(WALL_X, UP)
	return CarrySim.new(balance, s)


## A mover at the window with the item in hand lets go while walking out.
func _throw(sim: CarrySim, data: ItemData, with_rope: bool) -> ItemState:
	var m: MoverState = sim.add_mover(Vector2(WALL_X + 30.0, UP))
	if with_rope:
		m.tool = rope
	var it: ItemState = sim.add_item(data, Vector2(WALL_X + 30.0, UP))
	sim.try_grab(m)
	m.vel.x = -165.0
	sim.release(m)
	for i: int in roundi(4.0 / DT):
		sim.step(DT)
	return it


func test_window_lets_things_out_and_the_fall_breaks_them() -> void:
	var sim := _world()
	var it: ItemState = _throw(sim, box, false)
	assert_true(it.base.x < WALL_X, "it went out of the window")
	assert_near(it.base.y, 0.0, 1.0, "it landed in the yard")
	assert_true(it.integrity < 70.0, "a two-storey fall breaks it (%.0f%%)" % it.integrity)


func test_wall_still_blocks_without_a_window() -> void:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-800, 0), Vector2(800, 0))
	s.add_floor(Vector2(WALL_X, UP), Vector2(800, UP))
	s.add_wall(WALL_X, UP - 280.0, UP + 10.0)
	var sim := CarrySim.new(balance, s)
	var it: ItemState = _throw(sim, box, false)
	assert_true(it.base.x > WALL_X, "a plain wall keeps it inside")
	assert_near(it.base.y, UP, 1.0, "still upstairs")


func test_mattress_underneath_saves_it() -> void:
	var sim := _world()
	# Where a thrown thing lands: about 130 px out from the wall.
	sim.add_item(mattress, Vector2(WALL_X - 130.0, 0.0))
	var it: ItemState = _throw(sim, box, false)
	assert_near(it.base.y, 0.0, 1.0, "it landed")
	assert_true(it.integrity > 95.0, "the mattress took the fall (%.0f%%)" % it.integrity)


func test_rope_lowers_it_whole_and_quietly() -> void:
	var sim := _world()
	var it: ItemState = _throw(sim, box, true)
	assert_true(it.base.x < WALL_X, "lowered outside")
	assert_near(it.base.y, 0.0, 1.0, "down in the yard")
	assert_near(it.integrity, 100.0, 0.01, "whole")
	assert_true(not it.roped, "off the rope once down")


## The sill stops a walker; a jump takes you over it and out.
func test_the_sill_stops_walking_but_not_a_jump() -> void:
	var sim := _world()
	var m: MoverState = sim.add_mover(Vector2(WALL_X + 40.0, UP))
	m.grounded = true
	m.move = -1.0
	for i: int in 60:
		sim.step(DT)
	assert_true(m.pos.x > WALL_X, "walking: the sill holds you in")
	m.jump = true
	for i: int in 90:
		sim.step(DT)
		m.jump = false
	assert_true(m.pos.x < WALL_X, "a jump takes you out")
