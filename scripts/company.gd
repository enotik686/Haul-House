class_name Company
extends RefCounted
## The moving company over time (pure, works on SaveData): the week of shifts
## and the garage rent, the shop (tools, van, caps), which houses take us.
## Player power never grows; choice does: more houses, more gear in the van, looks.

var save: SaveData
var catalog: Catalog
var economy: EconomyData


func _init(p_save: SaveData, p_catalog: Catalog) -> void:
	save = p_save
	catalog = p_catalog
	economy = p_catalog.economy


## The company rating: the average stars of the kept client reviews.
func rating() -> float:
	if save.reviews.is_empty():
		return economy.starting_rating
	var sum: float = 0.0
	for r: Dictionary in save.reviews:
		sum += float(r.get("stars", 0))
	return sum / save.reviews.size()


## 0 .. rating_steps.size(): how many steps the rating has reached.
func rating_tier() -> int:
	var t: int = 0
	for s: float in economy.rating_steps:
		if rating() >= s:
			t += 1
	return t


## What a met order pays at this rating.
func order_bonus_mul() -> float:
	var muls: PackedFloat32Array = economy.rating_bonus_mul
	return muls[mini(rating_tier(), muls.size() - 1)] if not muls.is_empty() else 1.0


func rent_due() -> int:
	return economy.rent_for_week(save.week)


## Books a finished shift. After the last shift of the week the rent is due:
## paid -> next week (rent grows); not enough -> the week starts over (cash
## kept, unlocked houses kept). Returns a report for the results screen:
## {week, shift, shifts_per_week, rent, week_earnings, settled, paid, next_week, new_best}.
func record_shift(r: ShiftResult) -> Dictionary:
	_record_journal(r)
	save.money += r.money
	save.money += r.order_bonus
	# Random addresses keep no records (there are too many of them).
	var ranked: bool = not String(r.house_id).begins_with("gen_")
	var best: int = save.best_scores.get(r.house_id, 0)
	r.new_best = r.money > best and r.money > 0 and ranked
	if r.money > best and ranked:
		save.best_scores[r.house_id] = r.money
	save.week_earnings += r.money + r.order_bonus
	save.shift_in_week += 1
	if not r.review.is_empty():
		save.reviews.push_front({"text": r.review["text"], "about": r.review.get("about", ""), "stars": r.review["stars"], "house": String(r.house_id)})
		if save.reviews.size() > SaveData.REVIEWS_KEPT:
			save.reviews.resize(SaveData.REVIEWS_KEPT)
	var report: Dictionary = {
		"week": save.week, "shift": save.shift_in_week, "shifts_per_week": economy.shifts_per_week,
		"rent": rent_due(), "week_earnings": save.week_earnings, "settled": false, "paid": false,
		"next_week": save.week, "new_best": r.new_best,
	}
	if save.shift_in_week < economy.shifts_per_week:
		return report
	report["settled"] = true
	if save.money >= report["rent"]:
		save.money -= report["rent"]
		save.week += 1
		save.weeks_paid += 1
		save.best_week = maxi(save.best_week, save.week)
		report["paid"] = true
	else:
		save.rent_failures += 1
		save.week = 1
	report["next_week"] = save.week
	save.shift_in_week = 0
	save.week_earnings = 0
	return report


func house_unlocked(h: HouseData) -> bool:
	return h.min_week <= save.best_week


## Tools are physical: every bought copy is one tool; loaded into the van it
## hangs on the gear rack during a shift, where anyone in the crew takes it.
func owned_count(id: StringName) -> int:
	return save.unlocked_tools.count(id)


func owns_tool(id: StringName) -> bool:
	return save.unlocked_tools.has(id)


func loaded_count(id: StringName) -> int:
	return save.equipped_tools.count(id)


## Buys one more copy (up to EconomyData.max_tool_copies); it goes into the
## van if there is room.
func buy_tool(t: ToolData) -> bool:
	if t == null or owned_count(t.id) >= economy.max_tool_copies or save.money < t.shop_price:
		return false
	save.money -= t.shop_price
	save.unlocked_tools.append(t.id)
	load_tool(t.id)
	return true


## Places in the van (the gear rack in the house).
func van_slots() -> int:
	return economy.van_slots(save.van_level)


## Loads one owned copy into the van. False if none is left or the van is full.
func load_tool(id: StringName) -> bool:
	if loaded_count(id) >= owned_count(id) or save.equipped_tools.size() >= van_slots():
		return false
	save.equipped_tools.append(id)
	return true


func unload_tool(id: StringName) -> bool:
	if not save.equipped_tools.has(id):
		return false
	save.equipped_tools.erase(id)
	return true


## What hangs on the van's rack this shift, in shop order.
func van_tools() -> Array[ToolData]:
	var out: Array[ToolData] = []
	for t: ToolData in catalog.tools:
		for n: int in mini(loaded_count(t.id), owned_count(t.id)):
			if out.size() < van_slots():
				out.append(t)
	return out




func van_upgrade_price() -> int:
	return economy.van_upgrade_price(save.van_level)


func buy_van_upgrade() -> bool:
	var price: int = van_upgrade_price()
	if price < 0 or save.money < price:
		return false
	save.money -= price
	save.van_level += 1
	return true


## Starter pieces (price 0) belong to everyone.
func owns_cosmetic(id: StringName) -> bool:
	if save.owned_cosmetics.has(id):
		return true
	var c: CosmeticData = catalog.cosmetic_by_id(id)
	return c != null and c.price <= 0


## Buys the piece if needed (and affordable), then puts it on player 1
## (`second` = the second player on the same screen).
func buy_or_wear(c: CosmeticData, second: bool = false) -> bool:
	if c == null:
		return false
	if not owns_cosmetic(c.id):
		if rank_locked(c):
			return false
		if save.money < c.price:
			return false
		save.money -= c.price
		save.owned_cosmetics.append(c.id)
	if second:
		save.outfit_p2[c.kind] = c.id
	else:
		save.outfit[c.kind] = c.id
	return true


## Pieces of a catalog slot, in shop order.
func cosmetics_for(slot: StringName) -> Array[CosmeticData]:
	var out: Array[CosmeticData] = []
	for c: CosmeticData in catalog.cosmetics:
		if c.kind == slot:
			out.append(c)
	return out


## The crew journal: experience (and the rank it buys), medals, the bestiary.
func _record_journal(r: ShiftResult) -> void:
	r.rank_before = Journal.rank_of(save.xp)
	r.xp_gained = Journal.xp_for(r.money, r.feats.size())
	save.xp += r.xp_gained
	_record_challenges(r)
	r.rank_after = Journal.rank_of(save.xp)
	for f: String in r.feats:
		if not save.medals.has(f):
			r.new_medals.append(f)
		save.medals[f] = int(save.medals.get(f, 0)) + 1
	for id: String in r.monsters_met:
		var e: Dictionary = save.bestiary.get_or_add(id, {"seen": 0, "caught": 0})
		e["seen"] = int(e.get("seen", 0)) + 1
	for id: String in r.collected:
		if not save.collection.has(id):
			r.new_rarities.append(id)
		save.collection[id] = int(save.collection.get(id, 0)) + 1
	for id: String in r.caught_by:
		var e: Dictionary = save.bestiary.get_or_add(id, {"seen": 0, "caught": 0})
		e["caught"] = int(e.get("caught", 0)) + 1


## Challenges of the week: the shift's stats add up; a finished one pays its
## reward and experience at once.
func _record_challenges(r: ShiftResult) -> void:
	if save.challenge_week != save.week:
		save.challenge_week = save.week
		save.challenge_progress = {}
		save.challenges_done = []
	for id: String in Journal.week_challenges(save.week):
		if save.challenges_done.has(id):
			continue
		var c: Array = Journal.CHALLENGES[id]
		var n: int = int(save.challenge_progress.get(id, 0)) + int(r.stats.get(c[1], 0))
		save.challenge_progress[id] = n
		if n >= int(c[2]):
			save.challenges_done.append(id)
			r.challenges_finished.append(id)
			r.challenge_reward += int(c[3])
			save.money += int(c[3])
			save.xp += Journal.XP_PER_CHALLENGE


## The piece needs a higher crew rank before it can be bought.
func rank_locked(c: CosmeticData) -> bool:
	return c != null and not owns_cosmetic(c.id) and Journal.rank_of(save.xp) < c.min_rank
