extends SceneTree
## Phase 15: summarises user://playtest.jsonl (one line per shift, written by
## GameManager) per house: shifts, win rate, money share, stars, corner drops,
## hits, catches, peak noise and when the first monster woke.
## godot --headless --path . -s res://tools/playtest_report.gd [-- file=<path>]


func _init() -> void:
	var path: String = "user://playtest.jsonl"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("file="):
			path = arg.substr(5)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		print("no play-test log at %s" % path)
		quit()
		return
	var by_house: Dictionary = {}
	while not f.eof_reached():
		var line: String = f.get_line().strip_edges()
		if line.is_empty():
			continue
		var d: Variant = JSON.parse_string(line)
		if d is Dictionary:
			var h: String = String(d.get("house", "?"))
			if h.begins_with("gen_"):
				h = "random"
			elif h.begins_with("daily_"):
				h = "daily"
			if not by_house.has(h):
				by_house[h] = []
			by_house[h].append(d)
	for h: String in by_house:
		var rows: Array = by_house[h]
		var n: float = rows.size()
		var sums: Dictionary = {"won": 0.0, "share": 0.0, "stars": 0.0, "corner_drops": 0.0, "hits": 0.0, "stuns": 0.0, "peak": 0.0, "time": 0.0}
		var first_wakes: Array[float] = []
		for d: Dictionary in rows:
			sums["won"] += 1.0 if d.get("won", false) else 0.0
			sums["share"] += float(d.get("money", 0)) / maxf(1.0, float(d.get("max", 1)))
			for k: String in ["stars", "corner_drops", "hits", "stuns", "peak", "time"]:
				sums[k] += float(d.get(k, 0))
			var wakes: Array = d.get("wakes", [])
			if not wakes.is_empty():
				first_wakes.append(float(wakes[0].get("t", 0)))
		var wake_text: String = "never woke"
		if not first_wakes.is_empty():
			var s: float = 0.0
			for t: float in first_wakes:
				s += t
			wake_text = "first wake in %d%% of shifts, avg at %.0f s" % [roundi(100.0 * first_wakes.size() / n), s / first_wakes.size()]
		print("%s: %d shifts, won %d%%, money %d%% of max, stars %.1f, time %.0f s, corner drops %.1f, hits %.1f, catches %.1f, peak noise %.0f, %s" % [
			h, n, roundi(100.0 * sums["won"] / n), roundi(100.0 * sums["share"] / n), sums["stars"] / n, sums["time"] / n,
			sums["corner_drops"] / n, sums["hits"] / n, sums["stuns"] / n, sums["peak"] / n, wake_text])
	quit()
