extends SceneTree
## Dev: the Shadow in the family house goes to a sound; prints where it ends
## up and how often it turned around in the last 5 s (a jitter shows up as
## many late flips).

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gm: Node = root.get_node(^"GameManager")
	gm.set(&"balance", load("res://resources/balance.tres"))
	var house: HouseData = load("res://resources/houses/family_house.tres")
	var surf: WalkSurfaces = house.layout.build_surfaces()
	var sim := CarrySim.new(gm.get(&"balance") as GameBalance, surf)
	var nav := NavGraph.new(surf)
	var p: MoverState = sim.add_mover(Vector2(-60, 0))
	p.grounded = true
	for spot: Vector2 in [Vector2(150, 0), Vector2(300, -140), Vector2(300, -280), Vector2(470, 0), Vector2(520, -280), Vector2(-40, 0), Vector2(100, -280), Vector2(60, 0)]:
		var ms := MonsterSim.new(house.monster, sim, nav)
		ms.wake(PackedVector2Array([Vector2(1100, 0)]))
		var late: int = 0
		var last: int = ms.body.face
		var last_x: float = ms.body.pos.x
		var moves: int = 0
		for i: int in 900:
			if i % 60 == 0:
				ms.hear(30.0, spot, 0, -1)
			ms.step(1.0 / 60.0, 40.0)
			if i > 600 and i < 606 and spot == Vector2(300, -140):
				print("  f%d x %.2f y %.2f stairs %s climb %s vel %.1f grounded %s" % [i, ms.body.pos.x, ms.body.pos.y, ms.body.on_stairs, ms.body.climb, ms.body.vel.x, ms.body.grounded])
			if i > 600:
				if ms.body.face != last:
					late += 1
				if absf(ms.body.pos.x - last_x) > 0.01:
					moves += 1
			last = ms.body.face
			last_x = ms.body.pos.x
		print("sound %s -> at %s stairs %s, late flips %d, moving frames %d, mood %d" % [spot, ms.body.pos, ms.body.on_stairs, late, moves, ms.mood])
	_nav_debug(nav)
	_verts(nav)
	quit()


func _nav_debug(nav: NavGraph) -> void:
	for x: float in [143.0, 148.5]:
		print("  nav from %.1f: %s" % [x, nav.next_step(Vector2(x, 0), false, Vector2(300, -140), true, 0, 0)])
		print("  nav from %.1f: %s  (goal floor below)" % [x, nav.next_step(Vector2(x, 0), false, Vector2(300, -140), false, 0, 0)])


func _verts(nav: NavGraph) -> void:
	for i: int in nav._verts.size():
		var v: Vector2 = nav._verts[i]
		if v.x < 600 and nav._vlanes[i] == 0:
			print("  v%d %s" % [i, v])
	var sf: int = nav._locate(Vector2(143, 0), false, 0)
	var st: int = nav._locate(Vector2(300, -140), true, 0)
	print("  locate from %d to %d" % [sf, st])
	print("  path from 143: ", nav._path(Vector2(143, 0), sf, Vector2(300, -140), st)["nodes"])
	print("  path from 148.5: ", nav._path(Vector2(148.5, 0), nav._locate(Vector2(148.5, 0), false, 0), Vector2(300, -140), st)["nodes"])
