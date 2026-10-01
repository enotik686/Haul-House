class_name Orders
extends RefCounted
## Client orders (pure, tested): which ones a house can take, the three on the
## board this shift, and whether a finished shift met one.


## Orders that make sense for this house (an item order needs that item).
static func for_house(pool: Array[OrderData], house: HouseData, tier: int = 99, rank: int = 99) -> Array[OrderData]:
	var out: Array[OrderData] = []
	for o: OrderData in pool:
		# Better clients call a company with a better rating.
		if o.min_tier > tier or o.min_rank > rank:
			continue
		if o.condition == &"item":
			var has: bool = false
			for d: ItemData in house.items:
				if d.id == o.item:
					has = true
			if not has:
				continue
		out.append(o)
	return out


## Up to `count` different orders for the board, the same for the same `seed`
## (the week and shift), so the host and a reloaded game agree.
static func board(pool: Array[OrderData], house: HouseData, seed: int, count: int = 3, tier: int = 99, rank: int = 99) -> Array[OrderData]:
	var list: Array[OrderData] = for_house(pool, house, tier, rank)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i: int in range(list.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: OrderData = list[i]
		list[i] = list[j]
		list[j] = t
	return list.slice(0, mini(count, list.size()))


## True when the shift met the order.
static func done(o: OrderData, r: ShiftResult) -> bool:
	match o.condition:
		&"no_broken":
			if r.delivered_count == 0:
				return false
			for e: Dictionary in r.items:
				if e["delivered"] and float(e["integrity"]) < o.threshold:
					return false
			return true
		&"quiet":
			return r.delivered_count > 0 and r.peak_noise < o.threshold
		&"fast":
			return r.won and r.time < o.threshold
		&"item":
			for e: Dictionary in r.items:
				if StringName(e["id"]) == o.item and e["delivered"] and float(e["integrity"]) >= o.threshold:
					return true
			return false
		&"no_wakes":
			return r.delivered_count > 0 and r.wakes == 0
		&"all":
			return r.won
	return false
