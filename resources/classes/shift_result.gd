class_name ShiftResult
extends Resource
## Outcome of one shift, passed from the house to the results screen.

@export var house_id: StringName = &""
@export var won: bool = false
## The crew chose to bank its cargo before dawn, without clearing the house.
@export var left_early: bool = false
@export var money: int = 0
@export var max_money: int = 0
@export var delivered_count: int = 0
@export var total_count: int = 0
@export var time: float = 0.0
@export var stuns: int = 0
@export var stumbles: int = 0
@export var wakes: int = 0
@export var stars: int = 0
## One entry per house item: {"id": StringName, "name": String, "delivered": bool,
## "integrity": float, "value": int}. Drives the damage list on the results screen.
@export var items: Array[Dictionary] = []
## Set by SaveManager.record_shift when this beats the house best.
@export var new_best: bool = false
## Funny awards: [{title, name, detail, value}] (see Awards.compute).
@export var awards: Array[Dictionary] = []
## The loudest the house got (0..100), for the "quiet shift" review.
@export var peak_noise: float = 0.0
## The client's review (Reviews.pick): {id, text, about, stars}.
@export var review: Dictionary = {}
## The client order taken for this shift ("" = none), whether it was met and
## the bonus paid for it.
@export var order_text: String = ""
@export var order_done: bool = false
@export var order_bonus: int = 0
## Play-test telemetry: damage hits, corner drops, wakes [{monster, t}], mode, crew.
@export var playtest: Dictionary = {}


## Stars by share of the house maximum; thresholds come from GameBalance.
static func compute_stars(earned: int, maximum: int, thresholds: PackedFloat32Array) -> int:
	if maximum <= 0:
		return 0
	var share: float = float(earned) / float(maximum)
	var result: int = 0
	for threshold: float in thresholds:
		# Thresholds are float32; an exact 30% share must still earn the star.
		if share >= threshold - 0.00001:
			result += 1
	return result
## The journal: feats (Journal.MEDALS ids) earned this shift, monsters met
## (woke during it) and those that caught one of our movers.
@export var feats: PackedStringArray = PackedStringArray()
@export var monsters_met: PackedStringArray = PackedStringArray()
@export var caught_by: PackedStringArray = PackedStringArray()
## Crew experience this shift and the rank before / after (Company sets them).
@export var xp_gained: int = 0
@export var rank_before: int = 0
@export var rank_after: int = 0
@export var new_medals: PackedStringArray = PackedStringArray()
## Counts for the challenges of the week (stat -> n this shift) and the
## challenges this shift finished (ids, Company sets them) with their reward.
@export var stats: Dictionary = {}
@export var challenges_finished: PackedStringArray = PackedStringArray()
@export var challenge_reward: int = 0
## Rarities delivered this shift (ids) and the ones new to the shelf.
@export var collected: PackedStringArray = PackedStringArray()
@export var new_rarities: PackedStringArray = PackedStringArray()
