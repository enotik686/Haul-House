extends SceneTree
## Phase 5 acceptance test: two processes on one PC carry a sofa up the stairs
## through NetService with artificial latency, and both measure how smoothly
## the sofa moves on their screen.
##
##   godot --headless --path . --max-fps 60 -s res://tools/net_test.gd -- role=host latency=150
##   godot --headless --path . --max-fps 60 -s res://tools/net_test.gd -- role=client latency=150
##
## Host: grabs the right end, then walks up the stairs holding "climb".
## Client: driven by Bob's brain (no trips): takes the left end via a grab
## request and keeps the spacing through the network.
## Writes user://net_test_<role>.json and prints a summary.
## Jitter metric: per-frame change of the sofa's velocity (px/s). Smooth
## carrying stays small; a snap or stutter shows as a spike.

const HOUSE: String = "res://tests/fixtures/net_stairs_house.tres"
const EVENTS_HOUSE: String = "res://tests/fixtures/net_events_house.tres"
## A velocity change above this within one frame counts as a visible jerk.
const SPIKE: float = 90.0

var role: String = "host"
var latency: float = 150.0
var duration: float = 26.0
## Drop-in mode: the host starts alone, the client joins the running shift.
var dropin: bool = false
var join_delay: float = 4.0
## Voice check: the client sends a 440 Hz tone instead of the mic.
var voice: bool = false
var _gains: Array[float] = []
## House events check (events=1): a house whose outage starts at once; the
## client walks to the fuse box and holds E through the network, both sides
## report the event state they see.
var events: bool = false
## Hiding check (hide=1): the client walks to the yard bush and hides with E;
## both report whether the host counts its mover as hidden.
var hide: bool = false
## Optional screenshot "path@seconds" (needs a window, not --headless).
var shot_path: String = ""
var shot_time: float = -1.0

## Untyped on purpose: this script loads before the autoloads exist, and the
## House class refers to them.
var _house: Node3D
var _bob: BotBrain
var _state: String = "approach"
var _t: float = 0.0
var _started: bool = false
var _samples: Array = []
var _prev_center: Vector2 = Vector2.INF
var _prev_vel: Vector2 = Vector2.INF
var _last_center: Vector2 = Vector2.ZERO
var _last_holders: int = 0


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var kv: PackedStringArray = arg.split("=", true, 1)
		if kv.size() == 2:
			match kv[0]:
				"role":
					role = kv[1]
				"latency":
					latency = kv[1].to_float()
				"time":
					duration = kv[1].to_float()
				"voice":
					voice = kv[1] == "1"
				"hide":
					hide = kv[1] == "1"
				"events":
					events = kv[1] == "1"
				"dropin":
					dropin = kv[1] == "1"
				"shot":
					var sp: PackedStringArray = kv[1].rsplit("@", true, 1)
					shot_path = sp[0]
					shot_time = sp[1].to_float()
	# Never hang: give up well after the test should be over.
	create_timer(duration + 45.0).timeout.connect(func() -> void:
		print("[%s] TIMEOUT" % role)
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var net: Node = root.get_node(^"NetService")
	if voice and role == "client":
		root.get_node(^"VoiceService").set(&"test_tone_hz", 440.0)
	net.set(&"latency_ms", latency)
	net.set(&"jitter_ms", latency * 0.2)
	var bus: Node = root.get_node(^"EventBus")
	if role == "host":
		net.call(&"host")
		if not dropin:
			await bus.net_peer_joined
			await create_timer(0.5).timeout
		root.get_node(^"GameManager").call(&"start_net_shift", load(EVENTS_HOUSE if events else HOUSE))
	else:
		if dropin:
			await create_timer(join_delay).timeout
		for attempt: int in 50:
			net.call(&"join", "127.0.0.1")
			var ok: bool = await _wait_connected(bus)
			if ok:
				break
			await create_timer(0.3).timeout
	while current_scene == null or not current_scene.has_method(&"finish_from_host"):
		await process_frame
	_house = current_scene as Node3D
	await process_frame
	if hide:
		_house.set(&"autopilot", _hide_pilot)
	elif events:
		_house.set(&"autopilot", _events_pilot)
	elif role == "host":
		_house.set(&"autopilot", _host_pilot)
	else:
		var data: BotData = (_balance().bot as BotData).duplicate()
		data.trip_interval_min = 1e9
		data.trip_interval_max = 1e9
		# In step with the host, who walks at full pace.
		data.pace = 1.0
		var sim: CarrySim = _house.get(&"sim")
		_bob = BotBrain.new(data, sim, _house.get(&"nav"), _house.get(&"player"), sim.movers[0], 5)
		_house.set(&"autopilot", _client_pilot)
	_started = true
	print("[%s] started, latency %d ms, movers %d" % [role, latency, (_house.get(&"sim") as CarrySim).movers.size()])


func _balance() -> GameBalance:
	return root.get_node(^"GameManager").get(&"balance")


func _wait_connected(bus: Node) -> bool:
	var result: Array = [false, false]
	var on_ok := func() -> void:
		result[0] = true
		result[1] = true
	var on_fail := func() -> void:
		result[1] = true
	bus.net_connected.connect(on_ok, CONNECT_ONE_SHOT)
	bus.net_failed.connect(on_fail, CONNECT_ONE_SHOT)
	var waited: float = 0.0
	while not result[1] and waited < 3.0:
		await process_frame
		waited += 1.0 / 60.0
	if bus.net_connected.is_connected(on_ok):
		bus.net_connected.disconnect(on_ok)
	if bus.net_failed.is_connected(on_fail):
		bus.net_failed.disconnect(on_fail)
	return result[0]


func _host_pilot(h: Node3D, _dt: float) -> void:
	var p: MoverState = h.get(&"player")
	var sim: CarrySim = h.get(&"sim")
	var sofa: ItemState = sim.items[0]
	p.move = 0.0
	p.climb = false
	p.grab = false
	match _state:
		"approach":
			var gx: float = sim.grip_pos(sofa, 1).x
			if absf(p.pos.x - gx) > 3.0:
				p.move = signf(gx - p.pos.x) * (1.0 if absf(p.pos.x - gx) > 20.0 else 0.3)
			else:
				p.grab = true
				_state = "wait"
		"wait":
			if sofa.holder_count() == 2:
				_state = "carry"
		"carry":
			p.move = 1.0
			p.climb = true
			if p.pos.y <= -279.0 and p.pos.x > 1000.0:
				_state = "done"


func _client_pilot(_h: Node3D, dt: float) -> void:
	_bob.think(dt)


func _process(delta: float) -> bool:
	if not _started:
		return false
	if not is_instance_valid(_house):
		# The host ended the session first: report what we have.
		_started = false
		_report()
		quit()
		return false
	_t += delta
	var sofa: ItemState = (_house.get(&"sim") as CarrySim).items[0]
	var held: bool = sofa.holder_count() == 2
	_last_holders = sofa.holder_count()
	if voice and role == "host":
		var voices: Dictionary = _house.get(&"_voices")
		for s: Variant in voices.values():
			_gains.append((s as VoiceSpeaker).gain)
	_last_center = sofa.center
	var c: Vector2 = sofa.center
	if _prev_center != Vector2.INF and delta > 0.0:
		var v: Vector2 = (c - _prev_center) / delta
		if _prev_vel != Vector2.INF:
			_samples.append({"t": _t, "held": held, "dv": (v - _prev_vel).length(), "x": c.x, "y": c.y,
				"moving": v.length() > 20.0})
		_prev_vel = v
	_prev_center = c
	if shot_time >= 0.0 and _t >= shot_time:
		shot_time = -1.0
		root.get_viewport().get_texture().get_image().save_png(shot_path)
		print("[%s] screenshot %s" % [role, shot_path])
	if _t >= duration:
		_started = false
		_report()
		_finish_run.call_deferred()
	return false


func _finish_run() -> void:
	# The host lingers so the client can finish its own measurement.
	if role == "host":
		await create_timer(8.0).timeout
	quit()


func _report() -> void:
	var dvs: Array[float] = []
	var spikes: int = 0
	var carried_time: float = 0.0
	var prev_t: float = 0.0
	for s: Dictionary in _samples:
		var step: float = s["t"] - prev_t
		prev_t = s["t"]
		if not (s["held"] and s["moving"]):
			continue
		carried_time += step
		dvs.append(s["dv"])
		if s["dv"] > SPIKE:
			spikes += 1
	dvs.sort()
	var pct := func(p: float) -> float: return dvs[mini(dvs.size() - 1, floori(p * dvs.size()))] if not dvs.is_empty() else -1.0
	var summary: Dictionary = {
		"role": role, "latency_ms": latency, "carried_moving_s": carried_time,
		"frames": dvs.size(), "dv_p50": pct.call(0.5), "dv_p95": pct.call(0.95), "dv_p99": pct.call(0.99),
		"dv_max": dvs.back() if not dvs.is_empty() else -1.0, "spikes": spikes,
		"end_center": [_last_center.x, _last_center.y], "holders": _last_holders,
		"host_state": _state,
		"voice_in": root.get_node(^"VoiceService").get(&"packets_received"),
		"voice_out": root.get_node(^"VoiceService").get(&"packets_sent"),
		"voice_rms": root.get_node(^"VoiceService").get(&"last_received_rms"),
		"voice_gain_max": _gains.max() if not _gains.is_empty() else -1.0,
		"voice_gain_min": _gains.min() if not _gains.is_empty() else -1.0,
		"house_events": _events_summary() if events else {},
		"client_hide": (_house.get(&"sim") as CarrySim).movers[1].hide if hide and (_house.get(&"sim") as CarrySim).movers.size() > 1 else -2,
	}
	var path: String = "user://net_test_%s.json" % role
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"summary": summary, "samples": _samples}))
	f.close()
	print("[%s] RESULT %s" % [role, JSON.stringify(summary)])
	print("[%s] samples: %s" % [role, ProjectSettings.globalize_path(path)])


## events=1: the host stands still; the client walks to the fuse box once the
## power is out and holds E there (a "fix" request the host checks).
func _events_pilot(h: Node3D, _dt: float) -> void:
	var p: MoverState = h.get(&"player")
	p.move = 0.0
	p.climb = false
	p.grab = false
	if role != "client":
		return
	var hev: HouseEvents = h.get(&"house_events")
	var grid: PowerGrid = hev.power() if hev != null else null
	if grid == null or not grid.is_out():
		return
	var dx: float = grid.spot.x - p.pos.x
	if absf(dx) > 20.0:
		p.move = signf(dx)
	else:
		p.grab = true


func _events_summary() -> Dictionary:
	var hev: HouseEvents = _house.get(&"house_events")
	if hev == null:
		return {}
	var pt: Dictionary = _house.get(&"_playtest")
	return {"pack": Array(hev.pack()), "events": pt.get("events", []), "done": pt.get("events_done", [])}


## hide=1: the client walks to the yard bush and presses E once there.
var _hide_pressed: bool = false

func _hide_pilot(h: Node3D, _dt: float) -> void:
	var p: MoverState = h.get(&"player")
	p.move = 0.0
	p.climb = false
	p.grab = false
	if role != "client" or _hide_pressed:
		return
	var sim: CarrySim = h.get(&"sim")
	var bush: Dictionary = {}
	for s: Dictionary in sim.hides:
		if s["kind"] == &"bush":
			bush = s
	if bush.is_empty():
		return
	var dx: float = float(bush["x"]) - p.pos.x
	if absf(dx) > 15.0:
		p.move = signf(dx)
	elif _t > 3.0:
		p.grab = true
		_hide_pressed = true
