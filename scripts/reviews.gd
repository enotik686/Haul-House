class_name Reviews
extends RefCounted
## Picks the client's review of a shift (pure, tested): among the reviews whose
## condition the shift meets, the highest priority wins; ties are broken by
## `seed`. Returns {text (Russian id, "%s" filled with the item's id-name),
## stars}; empty when the pool is empty.


static func pick(pool: Array[ReviewData], r: ShiftResult, seed: int = 0) -> Dictionary:
	var best: Array[ReviewData] = []
	var best_p: int = -1
	var subject: Dictionary = {}
	for rev: ReviewData in pool:
		var about: String = _matches(rev, r)
		if about == "!":
			continue
		if rev.priority > best_p:
			best_p = rev.priority
			best.clear()
			subject.clear()
		if rev.priority == best_p:
			best.append(rev)
			subject[rev.id] = about
	if best.is_empty():
		return {}
	var chosen: ReviewData = best[absi(seed) % best.size()]
	return {"id": chosen.id, "text": chosen.text, "about": subject.get(chosen.id, ""), "stars": chosen.stars}


## "!" when the review does not fit the shift, else the item name it is about
## ("" when about nothing in particular).
static func _matches(rev: ReviewData, r: ShiftResult) -> String:
	match rev.condition:
		&"item_broken":
			for e: Dictionary in r.items:
				if e["delivered"] and StringName(e["id"]) == rev.item and float(e["integrity"]) < rev.threshold:
					return String(e["name"])
			return "!"
		&"any_broken":
			var worst: Dictionary = {}
			for e: Dictionary in r.items:
				if e["delivered"] and float(e["integrity"]) < rev.threshold and (worst.is_empty() or e["integrity"] < worst["integrity"]):
					worst = e
			return String(worst["name"]) if not worst.is_empty() else "!"
		&"catches":
			return "" if r.stuns >= rev.threshold else "!"
		&"wakes":
			return "" if r.wakes >= rev.threshold else "!"
		&"quiet":
			return "" if r.won and r.peak_noise < rev.threshold else "!"
		&"all_delivered":
			if not r.won:
				return "!"
			for e: Dictionary in r.items:
				if float(e["integrity"]) < rev.threshold:
					return "!"
			return ""
		&"nothing":
			return "" if r.delivered_count == 0 else "!"
		&"fast":
			return "" if r.won and r.time < rev.threshold else "!"
		&"default":
			return ""
	return "!"


## The review's text for display: translated, "%s" filled with its item.
static func text_of(rev: Dictionary) -> String:
	var text: String = TranslationServer.translate(String(rev.get("text", "")))
	if text.contains("%s"):
		text = text % TranslationServer.translate(String(rev.get("about", "")))
	return text
