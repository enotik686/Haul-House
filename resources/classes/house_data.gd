class_name HouseData
extends Resource
## One house: shift rules, item list, monster. Geometry lives in the house scene.

@export var id: StringName = &""
@export var display_name: String = ""
## Scene with floors, stairs, rooms and the van (Phase 2).
@export var scene: PackedScene
## The house as data (rooms, lanes, stairs, doors); the scene builds from it.
@export var layout: HouseLayout
## A generated house (HouseGenerator): its seed and theme (-1 / null = hand-made).
@export var generated_seed: int = -1
@export var theme: ThemeData
## House of the day: its UTC day number (-1 = not one).
@export var daily_day: int = -1
## The house's own colour (wallpaper tint, title card, the plinth plaque).
@export var accent: Color = Color(0.85, 0.66, 0.25)
## The house's own monster: wakes first and decides how noise is heard.
@export var monster: MonsterData
## More monsters living here, in waking order: each new noise peak wakes the
## next sleeping one. How many live here depends on the crew (monsters_for).
@export var extra_monsters: Array[MonsterData] = []
@export var monster_count: int = 1
## A crew this big (or bigger) gets one more monster, up to max_monsters.
@export var crowd_players: int = 3
@export var max_monsters: int = 3

@export_group("Shift")
@export var shift_duration: float = 200.0
## Russian message id shown at the start of the shift: this house's rule.
@export_multiline var rule_text: String = ""
## Noise decays this much faster (or slower) here.
@export var noise_decay_mul: float = 1.0
## The house's own background sound (assets/audio/ambience/<name>.wav): wind,
## clock, rain; empty = silence.
@export var ambience: StringName = &"wind"
## The company takes this house's contracts from this week on.
@export var min_week: int = 1

@export_group("Items")
## Items placed in the house; item_positions[i] is the floor point of items[i].
@export var items: Array[ItemData] = []
@export var item_positions: PackedVector2Array = PackedVector2Array()
## Depth lane of each item (missing = front row).
@export var item_lanes: PackedInt32Array = PackedInt32Array()
## Risk for a reward: a bonus treasure lying in the lair (the room where the
## first monster sleeps, HouseLayout.lair_room). Null = none.
@export var treasure: ItemData

@export_group("Events")
## The house fights back (Phase 15A.3): escalations during the shift, each
## warned and with a countermeasure (kinds: &"outage", &"jam"; HouseEventData).
@export var events: Array[HouseEventData] = []
## How many of them one shift draws (a seeded deck, HouseEvents).
@export var events_per_shift: int = 2

@export_group("Creaks")
@export var creak_interval_min: float = 20.0
@export var creak_interval_max: float = 32.0
## Creak noise grows from start to end over the shift.
@export var creak_noise_start: float = 18.0
@export var creak_noise_end: float = 40.0
@export var first_creak_time: float = 22.0


func max_money() -> int:
	var total: int = 0
	for item: ItemData in items:
		if not item.bonus:
			total += item.price
	return total


func creak_noise(shift_time: float) -> float:
	var t: float = clampf(shift_time / shift_duration, 0.0, 1.0)
	return lerpf(creak_noise_start, creak_noise_end, t)


## The monsters living in this house for a crew of `players`, waking order.
func monsters_for(players: int) -> Array[MonsterData]:
	var n: int = monster_count + (1 if players >= crowd_players else 0)
	n = mini(mini(n, max_monsters), 1 + extra_monsters.size())
	var out: Array[MonsterData] = [monster]
	for i: int in n - 1:
		out.append(extra_monsters[i])
	return out
