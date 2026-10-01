class_name Catalog
extends Resource
## Everything the game can offer, in display order: houses to pick, tools to
## bring. An explicit list (not a folder scan) so exported builds, where
## resources get renamed, still find them. Adding content = a .tres + a line here.

@export var houses: Array[HouseData] = []
@export var tools: Array[ToolData] = []
@export var cosmetics: Array[CosmeticData] = []
## Client reviews after a shift (Reviews.pick).
@export var reviews: Array[ReviewData] = []
## Client orders for the garage job board (Orders.board).
@export var orders: Array[OrderData] = []
@export var economy: EconomyData
## Kinds of nights a shift can fall on (NightData.pick).
@export var nights: Array[NightData] = []
## Rarities that sometimes lie in a house (GameManager.rarity_for), collected
## on the garage trophy shelf.
@export var rarities: Array[ItemData] = []


## Tools by ids joined with "+" (a combined loadout, see ToolData.combine).
func tools_by_ids(ids: String) -> ToolData:
	var list: Array[ToolData] = []
	for id: String in ids.split("+", false):
		var t: ToolData = tool_by_id(StringName(id))
		if t != null:
			list.append(t)
	return ToolData.combine(list)


func tool_by_id(id: StringName) -> ToolData:
	for t: ToolData in tools:
		if t.id == id:
			return t
	return null


func cosmetic_by_id(id: StringName) -> CosmeticData:
	for c: CosmeticData in cosmetics:
		if c.id == id:
			return c
	return null


func house_by_id(id: StringName) -> HouseData:
	for h: HouseData in houses:
		if h.id == id:
			return h
	return null


func order_by_id(id: StringName) -> OrderData:
	for o: OrderData in orders:
		if o.id == id:
			return o
	return null


func rarity_by_id(id: StringName) -> ItemData:
	for r: ItemData in rarities:
		if r.id == id:
			return r
	return null
