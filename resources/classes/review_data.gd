class_name ReviewData
extends Resource
## A client's review after a shift, picked by Reviews.pick: the most specific
## one whose condition the shift meets (highest priority). The text is a
## Russian message id; "%s" is replaced by the item it is about.

@export var id: StringName = &""
@export_multiline var text: String = ""
## The client's stars, 1..5 (not the shift's 3 stars).
@export_range(1, 5) var stars: int = 3
## &"item_broken" (item `item` delivered below `threshold` %), &"any_broken"
## (any delivered item below `threshold` %), &"catches" / &"wakes" (at least
## `threshold`), &"quiet" (won with peak noise under `threshold`),
## &"all_delivered" (won, every item at least `threshold` %), &"nothing"
## (nothing delivered), &"fast" (won in under `threshold` s), &"default".
@export var condition: StringName = &"default"
@export var item: StringName = &""
@export var threshold: float = 0.0
@export var priority: int = 0
