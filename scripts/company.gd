class_name Company
extends RefCounted
## The moving company over time (pure, works on SaveData): the week of shifts
## and the garage rent, the shop (tools, van, caps), which houses take us.
## Player power never grows; choice does: more houses, more tool slots, looks.

var save: SaveData
var catalog: Catalog
var economy: EconomyData


func _init(p_save: SaveData, p_catalog: Catalog) -> void:
	save = p_save
	catalog = p_catalog
	economy = p_catalog.economy


func rent_due() -> int:
	return economy.rent_for_week(save.week)


## Books a finished shift. After the last shift of the week the rent is due:
## paid -> next week (rent grows); not enough -> the week starts over (cash
## kept, unlocked houses kept). Returns a report for the results screen:
## {week, shift, shifts_per_week, rent, week_earnings, settled, paid, next_week, new_best}.
func record_shift(r: ShiftResult) -> Dictionary:
	save.money += r.money
	var best: int = save.best_scores.get(r.house_id, 0)
	r.new_best = r.money > best and r.money > 0
	if r.money > best:
		save.best_scores[r.house_id] = r.money
	save.week_earnings += r.money
	save.shift_in_week += 1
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


func owns_tool(id: StringName) -> bool:
	return save.unlocked_tools.has(id)


func buy_tool(t: ToolData) -> bool:
	if t == null or owns_tool(t.id) or save.money < t.shop_price:
		return false
	save.money -= t.shop_price
	save.unlocked_tools.append(t.id)
	return true


func tool_slots() -> int:
	return economy.tool_slots(save.van_level)


## Equips or unequips an owned tool; the oldest one drops when slots are full.
func toggle_equipped(id: StringName) -> void:
	if save.equipped_tools.has(id):
		save.equipped_tools.erase(id)
		return
	if not owns_tool(id):
		return
	save.equipped_tools.append(id)
	while save.equipped_tools.size() > tool_slots():
		save.equipped_tools.remove_at(0)


## The loadout as one ToolData (combined effects), null for none.
func loadout() -> ToolData:
	var list: Array[ToolData] = []
	for id: StringName in save.equipped_tools.slice(0, tool_slots()):
		var t: ToolData = catalog.tool_by_id(id)
		if t != null and owns_tool(id):
			list.append(t)
	return ToolData.combine(list)


func van_upgrade_price() -> int:
	return economy.van_upgrade_price(save.van_level)


func buy_van_upgrade() -> bool:
	var price: int = van_upgrade_price()
	if price < 0 or save.money < price:
		return false
	save.money -= price
	save.van_level += 1
	return true


func owns_cosmetic(id: StringName) -> bool:
	return save.owned_cosmetics.has(id)


## Buys the cosmetic if needed (and affordable), then wears it.
func buy_or_wear(c: CosmeticData) -> bool:
	if c == null:
		return false
	if not owns_cosmetic(c.id):
		if save.money < c.price:
			return false
		save.money -= c.price
		save.owned_cosmetics.append(c.id)
	save.cap = c.id
	return true


func cap_color(default: Color) -> Color:
	var c: CosmeticData = catalog.cosmetic_by_id(save.cap)
	return c.color if c != null else default
