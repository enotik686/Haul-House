class_name ThemeData
extends Resource
## What a generated house (HouseGenerator) is made of: room names per floor,
## their furniture, wallpapers and colours, the loot and monsters that can be
## in it, the yard, the facade. A new neighbourhood is a new ThemeData .tres.

@export var id: StringName = &""
## Russian: the street in the house's name ("%s, %d").
@export var street: String = "ул. Липовая"
@export_group("Rooms")
## Room names (Russian ids) by where they are: the ground floor's first room,
## the rest of the ground front row, the ground back row, upper floors, the top
## floor of a three-storey house.
@export var entry_room: String = "Прихожая"
@export var ground_rooms: PackedStringArray = PackedStringArray()
@export var back_rooms: PackedStringArray = PackedStringArray()
@export var upper_rooms: PackedStringArray = PackedStringArray()
@export var top_rooms: PackedStringArray = PackedStringArray()
## Room name -> props "model@x" (x from the room's left wall, px); names not
## listed get `default_props`.
@export var room_props: Dictionary = {}
@export var default_props: PackedStringArray = PackedStringArray()
@export_group("Look")
@export var wallpapers: Array[StringName] = [&"stripes", &"damask", &"checks", &"plain", &"wood", &"tiles"]
## Wall colour, accent colour, wall colour, accent colour, ...
@export var palette: PackedColorArray = PackedColorArray()
@export var floors: Array[StringName] = [&"planks", &"worn"]
@export var facades: PackedColorArray = PackedColorArray()
@export var roofs: PackedColorArray = PackedColorArray()
@export var accents: PackedColorArray = PackedColorArray()
@export var ambiences: Array[StringName] = [&"wind"]
@export var yard_props: PackedStringArray = PackedStringArray()
@export_group("Contents")
@export var items: Array[ItemData] = []
## Chance weight per item (same order); missing = 1.
@export var item_weights: PackedFloat32Array = PackedFloat32Array()
@export var monsters: Array[MonsterData] = []
## Laid under the throw window's floor somewhere (a mattress).
@export var cushion_item: ItemData
## House events every house of this theme gets (HouseData.events).
@export var events: Array[HouseEventData] = []
## The treasure every house of this theme hides in the lair (HouseData.treasure).
@export var treasure: ItemData
