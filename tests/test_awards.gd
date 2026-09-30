extends TestCase
## Stats behind the funny awards, and the awards themselves.

const DT: float = 1.0 / 60.0

var balance: GameBalance = load("res://resources/balance.tres") as GameBalance
var sofa: ItemData = load("res://resources/items/sofa.tres") as ItemData
var box: ItemData = load("res://resources/items/box.tres") as ItemData


func _sim() -> CarrySim:
	var s := WalkSurfaces.new()
	s.add_floor(Vector2(-700, 0), Vector2(1600, 0))
	s.add_floor(Vector2(600, -300), Vector2(1600, -300))
	var sim := CarrySim.new(balance, s)
	sim.delivery_zone = Rect2(-680, -170, 260, 200)
	return sim


func test_blame_for_a_drop() -> void:
	var sim := _sim()
	var it: ItemState = sim.add_item(box, Vector2(1000, -300))
	var m: MoverState = sim.add_mover(Vector2(1000, -300))
	m.pos.x = sim.grip_pos(it, 0).x
	sim.try_grab(m)
	sim.step(DT)
	# Walk off the upper floor edge? Simpler: drop it from high up.
	sim.release(m)
	it.base = Vector2(900, -900)
	it.grounded = false
	for i: int in 120:
		sim.step(DT)
	assert_true(m.damage_caused > 0.0, "whoever let go last broke it")
	assert_true(m.noise_made > 0.0, "and made the noise")


func test_abandon_counts() -> void:
	var sim := _sim()
	var it: ItemState = sim.add_item(sofa, Vector2(0, 0))
	var a: MoverState = sim.add_mover(Vector2.ZERO)
	var b: MoverState = sim.add_mover(Vector2.ZERO)
	a.pos.x = sim.grip_pos(it, 0).x
	sim.try_grab(a)
	b.pos.x = sim.grip_pos(it, 1).x
	sim.try_grab(b)
	sim.release(a)
	assert_eq(a.abandons, 1, "let go while the friend still held on")
	sim.release(b)
	assert_eq(b.abandons, 0, "last one out is not abandoning anyone")


func test_hauled_value_is_shared() -> void:
	var sim := _sim()
	var it: ItemState = sim.add_item(sofa, Vector2(-300, 0))
	var a: MoverState = sim.add_mover(Vector2.ZERO)
	var b: MoverState = sim.add_mover(Vector2.ZERO)
	a.pos.x = sim.grip_pos(it, 0).x
	sim.try_grab(a)
	b.pos.x = sim.grip_pos(it, 1).x
	sim.try_grab(b)
	a.move = -1.0
	b.move = -1.0
	for i: int in 300:
		sim.step(DT)
	assert_true(it.delivered, "delivered")
	assert_eq(a.hauled_value, 150)
	assert_eq(b.hauled_value, 150)


func test_awards_pick_the_worst_and_best() -> void:
	var movers: Array[MoverState] = []
	for i: int in 3:
		movers.append(MoverState.new())
	movers[0].noise_made = 12.0
	movers[1].noise_made = 40.0
	movers[1].abandons = 2
	movers[2].hauled_value = 600
	movers[2].damage_caused = 3.0
	var awards: Array[Dictionary] = Awards.compute(movers, PackedStringArray(["A", "B", "C"]))
	var by_title: Dictionary = {}
	for a: Dictionary in awards:
		by_title[a["title"]] = a
	assert_eq(by_title["Самый громкий"]["name"], "B")
	assert_eq(by_title["Сбежал от друга"]["name"], "B")
	assert_eq(by_title["Золотые руки"]["name"], "C")
	assert_true(not by_title.has("Уронил всё ценное"), "3% damage is not worth an award")
	assert_true(not by_title.has("Любимчик монстра"), "nobody was caught")


func test_new_awards_for_hunts_hiding_rescues_and_packing() -> void:
	var a := MoverState.new()
	var b := MoverState.new()
	a.times_hunted = 4
	a.hides_used = 3
	b.rescues = 1
	b.loads = 2
	var out: Array[Dictionary] = Awards.compute([a, b], PackedStringArray(["A", "B"]))
	var got: Dictionary = {}
	for aw: Dictionary in out:
		got[aw["title"]] = aw["name"]
	assert_eq(got.get("Живая приманка", ""), "A")
	assert_eq(got.get("Мастер пряток", ""), "A")
	assert_eq(got.get("Спасатель", ""), "B")
	assert_eq(got.get("Укладчик года", ""), "B")
