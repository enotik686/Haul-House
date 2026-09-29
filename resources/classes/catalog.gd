class_name Catalog
extends Resource
## Everything the game can offer, in display order: houses to pick, tools to
## bring. An explicit list (not a folder scan) so exported builds, where
## resources get renamed, still find them. Adding content = a .tres + a line here.

@export var houses: Array[HouseData] = []
@export var tools: Array[ToolData] = []


func tool_by_id(id: StringName) -> ToolData:
	for t: ToolData in tools:
		if t.id == id:
			return t
	return null


func house_by_id(id: StringName) -> HouseData:
	for h: HouseData in houses:
		if h.id == id:
			return h
	return null
