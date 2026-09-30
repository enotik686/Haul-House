class_name Outfit
extends RefCounted
## An outfit: one cosmetic id per slot (CosmeticData.SLOTS). Plain data so it
## goes into the save and over the network as a short string
## "hat_beanie,glasses_none,top_tee,bottom_jeans,look_male_a" (slot order;
## older 4-part strings get the default look).

const DEFAULT: Dictionary[StringName, StringName] = {
	&"hat": &"hat_beanie", &"glasses": &"glasses_none", &"top": &"top_tee", &"bottom": &"bottom_jeans",
	&"look": &"look_male_a",
}


static func encode(outfit: Dictionary[StringName, StringName]) -> String:
	var ids: PackedStringArray = []
	for slot: StringName in CosmeticData.SLOTS:
		ids.append(String(outfit.get(slot, DEFAULT[slot])))
	return ",".join(ids)


static func decode(text: String) -> Dictionary[StringName, StringName]:
	var out: Dictionary[StringName, StringName] = DEFAULT.duplicate()
	var ids: PackedStringArray = text.split(",")
	for i: int in mini(ids.size(), CosmeticData.SLOTS.size()):
		if not ids[i].is_empty():
			out[CosmeticData.SLOTS[i]] = StringName(ids[i])
	return out


## The pieces to draw, by slot (unknown ids fall back to the default piece).
static func pieces(outfit: Dictionary[StringName, StringName], catalog: Catalog) -> Dictionary[StringName, CosmeticData]:
	var out: Dictionary[StringName, CosmeticData] = {}
	for slot: StringName in CosmeticData.SLOTS:
		var c: CosmeticData = catalog.cosmetic_by_id(outfit.get(slot, DEFAULT[slot]))
		if c == null or c.kind != slot:
			c = catalog.cosmetic_by_id(DEFAULT[slot])
		if c != null:
			out[slot] = c
	return out
