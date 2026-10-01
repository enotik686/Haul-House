class_name SaveData
extends RefCounted
## Persistent progression. Stored as JSON (never as a Resource, so a save file
## cannot carry scripts). Bump SAVE_VERSION and extend migrate() on format changes.

const SAVE_VERSION: int = 5
## Client reviews kept for the garage wall (newest first).
const REVIEWS_KEPT: int = 10

var save_version: int = SAVE_VERSION
var money: int = 0
var week: int = 1
var shift_in_week: int = 0
## Money earned during the current week (for the week report).
var week_earnings: int = 0
## Highest week the company ever reached; unlocks houses and never goes down.
var best_week: int = 1
var weeks_paid: int = 0
var rent_failures: int = 0
## Tools the company owns.
var unlocked_tools: Array[StringName] = []
## Tools the player takes into the next shift (up to the van's slots).
var equipped_tools: Array[StringName] = []
var van_level: int = 0
var owned_cosmetics: Array[StringName] = []
## What the player wears: slot -> cosmetic id (see Outfit). outfit_p2 is the
## second player on the same screen.
var outfit: Dictionary[StringName, StringName] = Outfit.DEFAULT.duplicate()
var outfit_p2: Dictionary[StringName, StringName] = {
	&"hat": &"cap_orange", &"glasses": &"glasses_none", &"top": &"top_tee", &"bottom": &"bottom_jeans",
	&"look": &"look_female_a",
}
## house id -> best money
var best_scores: Dictionary[StringName, int] = {}
## Client reviews, newest first: {text, about, stars, house} (text = Russian id).
var reviews: Array[Dictionary] = []
## The crew journal (Journal): experience, medals (id -> times earned) and the
## bestiary (monster id -> {"seen": n, "caught": n}).
var xp: int = 0
var medals: Dictionary = {}
var bestiary: Dictionary = {}
## Challenges of the week: progress (id -> n) and the ids finished; for week.
var challenge_week: int = 0
var challenge_progress: Dictionary = {}
var challenges_done: Array = []
## The trophy shelf: rarity id -> times delivered (Catalog.rarities).
var collection: Dictionary = {}


func to_dict() -> Dictionary:
	var best: Dictionary = {}
	for key: StringName in best_scores:
		best[String(key)] = best_scores[key]
	return {
		"save_version": save_version,
		"money": money,
		"week": week,
		"shift_in_week": shift_in_week,
		"week_earnings": week_earnings,
		"best_week": best_week,
		"weeks_paid": weeks_paid,
		"rent_failures": rent_failures,
		"unlocked_tools": _strings(unlocked_tools),
		"equipped_tools": _strings(equipped_tools),
		"van_level": van_level,
		"owned_cosmetics": _strings(owned_cosmetics),
		"outfit": Outfit.encode(outfit),
		"outfit_p2": Outfit.encode(outfit_p2),
		"best_scores": best,
		"reviews": reviews,
		"xp": xp,
		"medals": medals,
		"bestiary": bestiary,
		"challenge_week": challenge_week,
		"challenge_progress": challenge_progress,
		"challenges_done": challenges_done,
		"collection": collection,
	}


static func from_dict(data: Dictionary) -> SaveData:
	var s := SaveData.new()
	var m: Dictionary = migrate(data)
	s.money = int(m.get("money", 0))
	s.week = int(m.get("week", 1))
	s.shift_in_week = int(m.get("shift_in_week", 0))
	s.week_earnings = int(m.get("week_earnings", 0))
	s.best_week = int(m.get("best_week", 1))
	s.weeks_paid = int(m.get("weeks_paid", 0))
	s.rent_failures = int(m.get("rent_failures", 0))
	s.unlocked_tools = _names(m.get("unlocked_tools", []))
	s.equipped_tools = _names(m.get("equipped_tools", []))
	s.van_level = int(m.get("van_level", 0))
	s.owned_cosmetics = _names(m.get("owned_cosmetics", []))
	s.outfit = Outfit.decode(str(m.get("outfit", "")))
	for rv: Variant in m.get("reviews", []):
		if rv is Dictionary:
			s.reviews.append(rv)
	if m.has("outfit_p2"):
		s.outfit_p2 = Outfit.decode(str(m["outfit_p2"]))
	s.xp = int(m.get("xp", 0))
	s.medals = (m.get("medals", {}) as Dictionary).duplicate(true)
	s.bestiary = (m.get("bestiary", {}) as Dictionary).duplicate(true)
	s.challenge_week = int(m.get("challenge_week", 0))
	s.challenge_progress = (m.get("challenge_progress", {}) as Dictionary).duplicate(true)
	s.challenges_done = (m.get("challenges_done", []) as Array).duplicate(true)
	s.collection = (m.get("collection", {}) as Dictionary).duplicate(true)
	var best: Dictionary = m.get("best_scores", {})
	for key: Variant in best:
		s.best_scores[StringName(str(key))] = int(best[key])
	return s


## Upgrades older save dictionaries step by step to SAVE_VERSION.
static func migrate(data: Dictionary) -> Dictionary:
	var out: Dictionary = data.duplicate(true)
	var version: int = int(out.get("save_version", 0))
	if version < 1:
		version = 1
	if version < 2:
		# v2: company progression (week report, van, cosmetics, equipped tools).
		out["best_week"] = maxi(1, int(out.get("week", 1)))
		out["week_earnings"] = 0
		out["weeks_paid"] = maxi(0, int(out.get("week", 1)) - 1)
		out["rent_failures"] = 0
		out["equipped_tools"] = []
		out["van_level"] = 0
		out["owned_cosmetics"] = []
		out["cap"] = ""
		version = 2
	if version < 3:
		# v3: a whole outfit instead of a cap; the cap becomes the hat.
		var hat: String = str(out.get("cap", ""))
		var o: Dictionary[StringName, StringName] = Outfit.DEFAULT.duplicate()
		if not hat.is_empty():
			o[&"hat"] = StringName(hat)
		out["outfit"] = Outfit.encode(o)
		out.erase("cap")
		version = 3
	if version < 4:
		# v4: client reviews for the garage wall.
		out["reviews"] = []
		version = 4
	if version < 5:
		# v5: the crew journal (rank experience, medals, bestiary).
		out["xp"] = 0
		out["medals"] = {}
		out["bestiary"] = {}
		version = 5
	out["save_version"] = version
	return out


static func _strings(list: Array[StringName]) -> Array[String]:
	var out: Array[String] = []
	for v: StringName in list:
		out.append(String(v))
	return out


static func _names(list: Variant) -> Array[StringName]:
	var out: Array[StringName] = []
	if list is Array:
		for v: Variant in list:
			out.append(StringName(str(v)))
	return out
