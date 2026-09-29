class_name SaveData
extends RefCounted
## Persistent progression. Stored as JSON (never as a Resource, so a save file
## cannot carry scripts). Bump SAVE_VERSION and extend migrate() on format changes.

const SAVE_VERSION: int = 1

var save_version: int = SAVE_VERSION
var money: int = 0
var week: int = 1
var shift_in_week: int = 0
var unlocked_tools: Array[StringName] = []
## house id -> best money
var best_scores: Dictionary[StringName, int] = {}


func to_dict() -> Dictionary:
	var tools: Array[String] = []
	for t: StringName in unlocked_tools:
		tools.append(String(t))
	var best: Dictionary = {}
	for key: StringName in best_scores:
		best[String(key)] = best_scores[key]
	return {
		"save_version": save_version,
		"money": money,
		"week": week,
		"shift_in_week": shift_in_week,
		"unlocked_tools": tools,
		"best_scores": best,
	}


static func from_dict(data: Dictionary) -> SaveData:
	var s := SaveData.new()
	var migrated: Dictionary = migrate(data)
	s.money = int(migrated.get("money", 0))
	s.week = int(migrated.get("week", 1))
	s.shift_in_week = int(migrated.get("shift_in_week", 0))
	for t: Variant in migrated.get("unlocked_tools", []):
		s.unlocked_tools.append(StringName(str(t)))
	var best: Dictionary = migrated.get("best_scores", {})
	for key: Variant in best:
		s.best_scores[StringName(str(key))] = int(best[key])
	return s


## Upgrades older save dictionaries step by step to SAVE_VERSION.
static func migrate(data: Dictionary) -> Dictionary:
	var out: Dictionary = data.duplicate(true)
	var version: int = int(out.get("save_version", 0))
	if version < 1:
		version = 1
	out["save_version"] = version
	return out
