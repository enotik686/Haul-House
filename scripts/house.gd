class_name House
extends Node2D
## Scene side of a shift. Builds WalkSurfaces from the scene's Line2D nodes,
## runs CarrySim at the physics rate, feeds it player input, turns sim events
## into EventBus signals, runs the monster (MonsterSim), fog and the shift
## clock. All gameplay rules live in the pure sims; this node only wires them.
##
## Expected children (see scenes/house/*.tscn):
##   Floors/*, Stairs/*  Line2D, walkable segments (first and last point)
##   Walls/*             Line2D, vertical blockers (x of the first point)
##   Van/DeliveryZone    Control, items whose center enters it are delivered
##   Spawn               Marker2D, player start (feet)
##   Actors              Node2D, items, movers and the monster body are added here
##   Backdrop/Rooms/*    Control rects, rooms for the fog
##   CreakPoints/*       Marker2D, where the house creaks
##   MonsterSpawns/*     Marker2D, where the monster may wake (floor points)
##   AtticEyes           Marker2D, sleeping monster's eyes
##   Fog, Overlay (noise rings, monster eyes), Hints, Camera2D, Hud

## Seconds after a fail before its replay clip is cut.
const HIGHLIGHT_AFTER: float = 1.5
## A hit this bad (integrity %) is a highlight.
const BIG_DAMAGE: float = 15.0
## Pause at the end of the replay before it loops.
const REPLAY_PAUSE: float = 1.0
## Light around the monster while a knocked-out player watches it.
const SPECTATOR_LIGHT: float = 0.8
## Night and dawn sky colors: the sky itself is the timer.
const SKY_NIGHT := Color(0.063, 0.102, 0.243)
const SKY_DAWN := Color(0.94, 0.6, 0.38)
## Voice gain between two players who both carry a radio, anywhere in the house.
const RADIO_GAIN: float = 0.85
## Gear rack: gap after the van and distance between hooks.
const RACK_GAP: float = 10.0
const RACK_SPACING: float = 38.0
## Shared camera on one screen: margin around both players, farthest zoom.
const COUCH_MARGIN := Vector2(220.0, 200.0)
const COUCH_MIN_ZOOM: float = 0.5
## Player colors by seat: blue, red, yellow, violet (green is Bob's).
const PLAYER_COLORS: Array[Color] = [Color(0.31, 0.63, 1.0), Color(1.0, 0.37, 0.43), Color(1.0, 0.82, 0.3), Color(0.72, 0.5, 1.0)]

## Used when the scene is run directly (F6 / MCP) without GameManager.
@export_file("*.tres") var fallback_house: String = "res://resources/houses/family_house.tres"

var house: HouseData
var sim: CarrySim
var nav: NavGraph
## The house's monsters in waking order (HouseData.monsters_for the crew).
var monsters: Array[MonsterSim] = []
var player: MoverState
## Players at this screen with their input action prefix ("" = the normal
## actions; local two-player uses "p1_" and "p2_" so each has own keys).
var local_players: Array[MoverState] = []
var _prefixes: PackedStringArray = PackedStringArray()
## Solo helper; null when GameBalance has no bot.
var bob: BotBrain
var _bob_view: Character
var time_left: float = 0.0
var over: bool = false
## Network glue; null in solo.
var net: NetShift
## Dev/test hook: when valid, called as autopilot.call(self, delta) every physics
## step instead of reading Input for the local player.
var autopilot: Callable
var _last_done: Array[bool] = []
## Character view per mover (index = mover id).
var _views: Array[Character] = []
## Remote players'"'"' voices by peer id (network shifts only).
var _voices: Dictionary[int, VoiceSpeaker] = {}
## Rolling record of the shift for the auto replay.
var recorder := Replay.new()
## When set before _ready, the house plays this clip instead of a live shift.
var replay_clip: Dictionary = {}
var _highlight: Dictionary = {}
var _highlight_at: float = -1.0
var _elapsed: float = 0.0
var _replay_t: float = 0.0
var _replay_frame: int = -1
## Awards computed by the host (clients show these).
var _host_awards: Array[Dictionary] = []

@onready var _actors: Node2D = $Actors
@onready var _hints: Node2D = $Hints
@onready var _camera: Camera2D = $Camera2D
@onready var _hud: Hud = $Hud
@onready var _stairs: Node2D = $Stairs
@onready var _van_label: CanvasItem = $Van/Label
@onready var _fog: Fog = $Fog
@onready var _overlay: Node2D = $Overlay


func _ready() -> void:
	house = GameManager.current_house
	if house == null:
		house = load(fallback_house) as HouseData
		GameManager.current_house = house
		GameManager.state = GameManager.State.SHIFT
		# Direct run (F6 / MCP): a van with one of every tool, to try them.
		GameManager.van_tool_ids = PackedStringArray()
		for t: ToolData in GameManager.catalog.tools:
			GameManager.van_tool_ids.append(String(t.id))
	get_tree().paused = false
	var balance: GameBalance = GameManager.balance
	var surfaces: WalkSurfaces = build_surfaces(self)
	sim = CarrySim.new(balance, surfaces)
	var zone: Control = $Van/DeliveryZone
	sim.delivery_zone = Rect2(zone.global_position, zone.size)
	sim.respawn_point = ($Spawn as Marker2D).position
	sim.fall_limit_y = lowest_floor_y(self) + balance.fall_limit

	for i: int in house.items.size():
		var state: ItemState = sim.add_item(house.items[i], house.item_positions[i])
		var view := Item.new()
		view.name = "Item%d_%s" % [i, house.items[i].id]
		_actors.add_child(view)
		view.setup(state)

	_build_rack(zone)
	nav = NavGraph.new(surfaces)
	# One seat (mover) per player: host first, then clients (GameManager.seats).
	var peers := PackedInt32Array([0])
	var replaying: bool = not replay_clip.is_empty()
	if replaying:
		peers.resize(maxi(1, _clip_movers()))
	elif NetService.is_online():
		peers = GameManager.seats if not GameManager.seats.is_empty() else NetService.peer_ids()
	# Two players on one screen: two seats, no network, no Bob.
	var couch: bool = not replaying and not NetService.is_online() and GameManager.mode == GameManager.Mode.LOCAL
	if couch:
		peers.append(0)
	for i: int in peers.size():
		add_seat(peers.size() > 1)
	player = sim.movers[0]
	set_outfit(0, SaveManager.data.outfit)
	local_players = [player]
	_prefixes = PackedStringArray([""])
	if couch:
		local_players.append(sim.movers[1])
		set_outfit(1, SaveManager.data.outfit_p2)
		_prefixes = PackedStringArray(["p1_", "p2_"])
	if replaying:
		_setup_replay()
	elif NetService.is_online():
		net = NetShift.new()
		net.name = "NetShift"
		add_child(net)
		net.setup(self, peers)
		player = sim.movers[net.local_index]
		local_players = [player]
		set_outfit(net.local_index, SaveManager.data.outfit)
		_hud.pause_tree = false
	elif balance.bot != null and not couch:
		var bob_body: MoverState = sim.add_mover(sim.respawn_point + Vector2(-45.0, 0.0))
		bob = BotBrain.new(balance.bot, sim, nav, bob_body, player)
		_bob_view = Character.new()
		_bob_view.name = "Bob"
		_actors.add_child(_bob_view)
		_bob_view.setup(bob_body, balance.bot.color, tr(balance.bot.display_name))
		_bob_view.set_outfit(Outfit.decode(balance.bot.outfit))

	var rooms: Array[Rect2] = []
	for r: Node in get_node(^"Backdrop/Rooms").get_children():
		if r is Control:
			rooms.append(Rect2((r as Control).position, (r as Control).size))
	_fog.setup(rooms, balance)
	_build_monsters(replaying, peers.size())
	if replaying:
		NoiseManager.reset()
	else:
		if net == null or net.is_host:
			NoiseManager.begin_shift(house, _markers(^"CreakPoints"))
		else:
			NoiseManager.reset()
		EventBus.noise_emitted.connect(_on_noise_emitted)
		EventBus.house_creaked.connect(_on_house_creaked)

	_camera.position = player.pos
	_camera.reset_smoothing()
	_hints.draw.connect(_draw_hints)
	_stairs.draw.connect(_draw_stair_steps)
	_stairs.queue_redraw()

	_hud.resume_pressed.connect(func() -> void: _hud.show_pause(false))
	_hud.menu_pressed.connect(_on_menu)
	time_left = house.shift_duration
	_refresh_hud()
	if replaying:
		_hud.set_status(tr("ПОВТОР — последние секунды перед провалом"))
		return
	if local_players.size() > 1:
		_hud.set_status(tr("Игрок 1: A/D W Пробел E, колесо или R/F — темп      Игрок 2: ←/→ ↑ правый Ctrl Enter, PgUp/PgDn — темп      Esc — пауза"))
	elif bob != null:
		_hud.set_status(tr("A/D — идти   W — на лестницу   Пробел — прыжок   E — взять/отпустить   Q — позвать Боба   Esc — пауза"))
	else:
		_hud.set_status(tr("A/D — идти   W — на лестницу   Пробел — прыжок   E — взять/отпустить   Esc — пауза"))
	_hud.toast(tr("Вывезите всё до рассвета. Тихо!"))
	if not house.rule_text.is_empty():
		_hud.toast(tr(house.rule_text), Hud.COL_LAMP)
	if bob != null:
		_hud.toast(tr("Боб ходит медленно: сбавь темп колёсиком мыши, иначе его угол упадёт"), Hud.COL_MUTE)
	_hud.set_pace(player.pace)


## Mouse wheel (or -/=, d-pad): the walking pace. Carrying with someone means
## walking in step, so the pace is the thing to agree on.
func _unhandled_input(event: InputEvent) -> void:
	if player == null or over or not replay_clip.is_empty():
		return
	for i: int in local_players.size():
		var step: float = 0.0
		if event.is_action_pressed(StringName(_prefixes[i] + "pace_up")):
			step = GameManager.balance.pace_step
		elif event.is_action_pressed(StringName(_prefixes[i] + "pace_down")):
			step = -GameManager.balance.pace_step
		if step == 0.0:
			continue
		var m: MoverState = local_players[i]
		m.pace = snappedf(clampf(m.pace + step, GameManager.balance.pace_min, 1.0), 0.01)
		if i == 0:
			_hud.set_pace(m.pace)
		get_viewport().set_input_as_handled()


func _read_input(m: MoverState, prefix: String) -> void:
	m.move = Input.get_axis(StringName(prefix + "move_left"), StringName(prefix + "move_right"))
	m.climb = Input.is_action_pressed(StringName(prefix + "climb"))
	m.back = Input.is_action_pressed(StringName(prefix + "back"))
	m.jump = Input.is_action_pressed(StringName(prefix + "jump"))
	m.grab = Input.is_action_pressed(StringName(prefix + "grab"))


func _physics_process(delta: float) -> void:
	if not replay_clip.is_empty():
		_play_replay(delta)
		return
	if over:
		return
	# Remote state first, so input (and bots) decide on what this frame shows.
	if net != null:
		net.pre_step()
	if autopilot.is_valid():
		autopilot.call(self, delta)
	else:
		for i: int in local_players.size():
			_read_input(local_players[i], _prefixes[i])
	if bob != null:
		if Input.is_action_just_pressed(&"call_bot"):
			bob.summon()
		bob.think(delta)
	# The charm tune overrides the feet of movers near a playing monster.
	for ms: MonsterSim in monsters:
		ms.apply_charm()
	sim.step(delta)
	var authority: bool = net == null or net.is_host
	if authority:
		for ms: MonsterSim in monsters:
			ms.step(delta, NoiseManager.level)
		# A noise peak wakes the next sleeping monster (one per peak).
		var peak: float = NoiseManager.model.take_peak()
		for ms: MonsterSim in monsters:
			if ms.can_wake(peak):
				ms.wake(_markers(^"MonsterSpawns"))
				# Waking takes the edge off: noise drops so players get a chance.
				NoiseManager.set_level(ms.data.noise_after_wake)
				break
		# Catches release items inside sim, so both lists go out after both steps.
		dispatch(sim.events)
		for ms: MonsterSim in monsters:
			dispatch(ms.events)
		_voice_noise(delta)
	if bob != null:
		dispatch(bob.events)
	if net != null:
		net.post_step(delta)
	_elapsed += delta
	recorder.record(delta, sim, monsters, NoiseManager.level, time_left)
	if _highlight_at >= 0.0 and _elapsed >= _highlight_at:
		_highlight = _replay_clip_now()
		_highlight_at = -1.0
	if not authority:
		# Clients get the clock and the end of the shift from the host.
		return

	time_left = maxf(0.0, time_left - delta)
	EventBus.shift_time_changed.emit(time_left)
	if sim.all_delivered():
		_finish(true)
	elif time_left <= 0.0:
		_finish(false)


func _process(_delta: float) -> void:
	_van_label.visible = player.item != null
	# Every mover (Bob too) lights the room they stand in.
	var feet: Array[Vector2] = []
	var scales := PackedFloat32Array()
	for m: MoverState in sim.movers:
		if m.present:
			feet.append(m.pos)
			var light: float = m.tool.light_radius_mul if m.tool != null else 1.0
			# A statue monster nearby eats the light.
			for ms: MonsterSim in monsters:
				light *= ms.light_scale(m.pos)
			scales.append(light)
	# Spectator: while you are knocked out you watch the nearest awake monster.
	var watched: MonsterSim = _nearest_awake(player.pos) if player.stun > 0.0 else null
	if watched != null:
		feet.append(watched.body.pos)
		scales.append(SPECTATOR_LIGHT)
	_fog.update_players(feet, scales)
	var focus: Vector2 = watched.body.pos if watched != null else player.pos
	if local_players.size() > 1:
		focus = _couch_focus()
	_camera.position = focus + Vector2(0, -80)
	_update_sky()
	_update_voices()
	if _bob_view != null:
		_bob_view.bubble = tr(bob.bubble) if not bob.bubble.is_empty() else ""
	_hints.queue_redraw()
	_refresh_hud()


## Two players on one screen share the camera: it looks at the middle and
## zooms out (down to COUCH_MIN_ZOOM) so both stay in the frame.
func _couch_focus() -> Vector2:
	var box := Rect2(local_players[0].pos, Vector2.ZERO)
	for m: MoverState in local_players:
		box = box.expand(m.pos)
	var view: Vector2 = get_viewport_rect().size
	var need: Vector2 = (box.size + COUCH_MARGIN * 2.0) / view
	var z: float = clampf(1.0 / maxf(need.x, need.y), COUCH_MIN_ZOOM, 1.0)
	_camera.zoom = _camera.zoom.lerp(Vector2(z, z), minf(1.0, get_process_delta_time() * 3.0))
	return box.get_center()


## Adds a mover for one more player (start of a shift or a drop-in) with its view.
func add_seat(named: bool = true) -> MoverState:
	var i: int = sim.movers.size()
	var m: MoverState = sim.add_mover(sim.respawn_point + Vector2(-45.0 * i, 0.0))
	var view := Character.new()
	view.name = "Player%d" % (i + 1)
	_actors.add_child(view)
	view.setup(m, PLAYER_COLORS[i % PLAYER_COLORS.size()], tr("Игрок %d") % (i + 1) if named else "")
	view.set_outfit(Outfit.DEFAULT)
	_views.append(view)
	return m


func _has_radio(m: MoverState) -> bool:
	return m.tool != null and m.tool.voice_everywhere


## Host/solo: talking is a noise for monsters that hear voices (MonsterData.
## voice_noise_per_sec), and always for a radio (ToolData.voice_noise_min_per_sec).
func _voice_noise(delta: float) -> void:
	if net == null:
		return
	for i: int in sim.movers.size():
		var m: MoverState = sim.movers[i]
		if not m.present:
			continue
		var level: float = VoiceService.local_level if m == player else 0.0
		var peer: int = net.seats[i] if i < net.seats.size() else 0
		if _voices.has(peer):
			level = _voices[peer].level
		if level <= 0.05:
			continue
		var rate: float = 0.0
		for ms: MonsterSim in monsters:
			rate = maxf(rate, ms.data.voice_noise_per_sec * level)
		if m.tool != null:
			rate = maxf(rate * m.tool.voice_noise_mul, m.tool.voice_noise_min_per_sec * level)
		if rate > 0.0:
			m.noise_made += rate * delta
			EventBus.noise_emitted.emit(rate * delta, m.pos, true, &"voice")


## Display names by mover index for awards.
func seat_names() -> PackedStringArray:
	var out := PackedStringArray()
	for m: MoverState in sim.movers:
		if bob != null and m == bob.body:
			out.append(tr(GameManager.balance.bot.display_name))
		elif net == null and local_players.size() < 2:
			out.append(tr("Ты"))
		else:
			out.append(tr("Игрок %d") % (m.id + 1))
	return out


## The sky warms up in the last part of the shift, so dawn reads without numbers.
func _update_sky() -> void:
	var sky: ColorRect = get_node_or_null(^"Backdrop/Sky")
	if sky == null or house.shift_duration <= 0.0:
		return
	var p: float = 1.0 - time_left / house.shift_duration
	sky.color = SKY_NIGHT.lerp(SKY_DAWN, clampf((p - 0.55) / 0.45, 0.0, 1.0) * 0.8)


## Plays a sound and keeps it for the replay.
func _sfx(sound: StringName, at: Vector2, volume_db: float = 0.0) -> void:
	Sfx.play(self, sound, at, volume_db)
	if replay_clip.is_empty():
		recorder.add_fx(sound, at, volume_db)


## The current record as a clip, with who is who (colors, local player).
func _replay_clip_now() -> Dictionary:
	var c: Dictionary = recorder.clip(house.id)
	var colors: Array[String] = []
	for v: Character in _views:
		colors.append(v.color.to_html())
	if _bob_view != null:
		colors.append(_bob_view.color.to_html())
	c["colors"] = colors
	c["local"] = player.id
	return c


func _clip_movers() -> int:
	var fr: Array = replay_clip.get("frames", [])
	return 0 if fr.is_empty() else floori(PackedFloat32Array(fr[0]["m"]).size() / float(Replay.MOVER_F))


## Replay mode: seat colors from the clip, camera on the recorded local player.
func _setup_replay() -> void:
	var colors: Array = replay_clip.get("colors", [])
	for i: int in mini(colors.size(), _views.size()):
		_views[i].color = Color.html(colors[i])
	player = sim.movers[clampi(int(replay_clip.get("local", 0)), 0, sim.movers.size() - 1)]


## Plays the clip into the sim state; effects fire as their frames pass; loops.
func _play_replay(delta: float) -> void:
	_replay_t += delta
	var total: float = Replay.duration(replay_clip)
	if _replay_t > total + REPLAY_PAUSE:
		_replay_t = 0.0
		_replay_frame = -1
	var info: Dictionary = Replay.apply(replay_clip, minf(_replay_t, total), sim, monsters)
	if info.is_empty():
		return
	for fx: Array in Replay.fx_between(replay_clip, _replay_frame, info["frame"]):
		var at := Vector2(fx[1], fx[2])
		if fx[0] == "ring":
			_spawn_ring(at, fx[3])
		else:
			Sfx.play(self, StringName(fx[0]), at, fx[3])
	_replay_frame = info["frame"]
	time_left = info["time_left"]
	NoiseManager.set_level(info["noise"])


## A fail worth replaying just happened: keep the clip a moment later, so the
## aftermath is in it too.
func _mark_highlight() -> void:
	if _highlight_at < 0.0:
		_highlight_at = _elapsed + HIGHLIGHT_AFTER


## Outfit for a seat (slot -> cosmetic id).
func set_outfit(index: int, ids: Dictionary[StringName, StringName]) -> void:
	if index < _views.size():
		_views[index].set_outfit(ids)


## Proximity voice for a remote player: plays at their mover (NetShift calls this).
func add_voice(peer_id: int, mover: MoverState) -> void:
	if _voices.has(peer_id):
		return
	var speaker := VoiceSpeaker.new()
	speaker.name = "Voice%d" % peer_id
	speaker.peer_id = peer_id
	speaker.mover = mover
	add_child(speaker)
	_voices[peer_id] = speaker
	VoiceService.register_speaker(peer_id, speaker)


## Voice loudness per listener: distance and rooms (a wall = silence).
func _update_voices() -> void:
	var b: GameBalance = GameManager.balance
	var my_room: int = _fog.room_of(player.pos)
	for peer: int in _voices:
		var s: VoiceSpeaker = _voices[peer]
		var m: MoverState = s.mover
		s.gain = VoiceMath.proximity_gain(player.pos, m.pos, my_room, _fog.room_of(m.pos),
			b.voice_full_distance, b.voice_max_distance) if m.present else 0.0
		# Two radios: heard across the whole house.
		if m.present and _has_radio(m) and _has_radio(player):
			s.gain = maxf(s.gain, RADIO_GAIN)
		_views[m.id].talking = s.level if s.gain > 0.0 else 0.0
	_views[player.id].talking = VoiceService.local_level if net != null else 0.0


## Floors, stairs and walls from Line2D children, in this node's space.
static func build_surfaces(root: Node2D) -> WalkSurfaces:
	var s := WalkSurfaces.new()
	for line: Line2D in _lines(root, ^"Floors"):
		var pts: PackedVector2Array = _points(root, line)
		for i: int in pts.size() - 1:
			s.add_floor(pts[i], pts[i + 1])
	for line: Line2D in _lines(root, ^"Stairs"):
		var pts: PackedVector2Array = _points(root, line)
		for i: int in pts.size() - 1:
			s.add_stairs(pts[i], pts[i + 1])
	for line: Line2D in _lines(root, ^"Walls"):
		var pts: PackedVector2Array = _points(root, line)
		if pts.size() >= 2:
			s.add_wall(pts[0].x, pts[0].y, pts[pts.size() - 1].y)
	return s


static func lowest_floor_y(root: Node2D) -> float:
	var y: float = 0.0
	for line: Line2D in _lines(root, ^"Floors"):
		for p: Vector2 in _points(root, line):
			y = maxf(y, p.y)
	return y


static func _lines(root: Node2D, path: NodePath) -> Array[Line2D]:
	var out: Array[Line2D] = []
	var group: Node = root.get_node_or_null(path)
	if group == null:
		return out
	for c: Node in group.get_children():
		if c is Line2D:
			out.append(c)
	return out


## Line points in `root` space. Works before the scene enters the tree.
static func _points(root: Node2D, line: Line2D) -> PackedVector2Array:
	var xf: Transform2D = Transform2D.IDENTITY
	var n: Node = line
	while n != null and n != root:
		if n is Node2D:
			xf = (n as Node2D).transform * xf
		n = n.get_parent()
	var out := PackedVector2Array()
	for p: Vector2 in line.points:
		out.append(xf * p)
	return out


## Turns sim/monster events into EventBus signals, toasts and popups. Also
## called by NetShift with events forwarded from the host.
func dispatch(events: Array[Dictionary]) -> void:
	for e: Dictionary in events:
		match e["type"]:
			&"noise":
				EventBus.noise_emitted.emit(e["amount"], e["position"], e["loud"], e.get("kind", &"impact"))
			&"thud":
				_sfx(&"thud", e["position"], Sfx.volume_for_noise((e["speed"] - 120.0) / 9.0))
			&"scrape":
				_sfx(&"scrape", e["position"], -8.0)
			&"spill":
				_sfx(&"spill", e["position"], -6.0)
			&"trip":
				_sfx(&"trip", e["position"], Sfx.volume_for_noise(9.0))
			&"grab":
				EventBus.item_grabbed.emit(e["item"], e["mover"], e["grip"])
				_sfx(&"grab", sim.items[e["item"]].center, -10.0)
			&"release":
				EventBus.item_released.emit(e["item"], e["mover"])
			&"damage":
				EventBus.item_damaged.emit(e["item"], e["amount"], e["integrity"])
				if e["amount"] >= BIG_DAMAGE:
					_mark_highlight()
				_popup(sim.items[e["item"]].center, "-%d%%" % roundi(e["amount"]), Hud.COL_DANGER)
			&"corner_drop":
				_sfx(&"thud", e["position"], Sfx.volume_for_noise(GameManager.balance.corner_drop_noise))
				_mark_highlight()
				var who: String = seat_names()[e["mover"]]
				_hud.toast(tr("Не в ногу! Угол упал у: %s") % who, Hud.COL_DANGER)
			&"gear":
				_sfx(&"grab", sim.movers[e["mover"]].pos + Vector2(0, -40), -10.0)
			&"grip_broken":
				EventBus.grip_broken.emit(e["item"])
				_mark_highlight()
				_hud.toast(tr("Хватка сорвалась!"), Hud.COL_DANGER)
			&"delivered":
				var it: ItemState = sim.items[e["item"]]
				EventBus.item_delivered.emit(e["item"], e["value"])
				_sfx(&"deliver", ($Van/DeliveryZone as Control).position + Vector2(120, 100), -4.0)
				EventBus.money_changed.emit(sim.money)
				_hud.toast(tr("%s в фургоне  +$%d") % [tr(it.data.display_name), e["value"]], Hud.COL_OK)
			&"chime":
				_sfx(&"chime", e["position"], Sfx.volume_for_noise(14.0))
				_hud.toast(tr("%s пробили!") % tr(sim.items[e["item"]].data.display_name), Hud.COL_LAMP)
			&"woke":
				EventBus.monster_woke.emit(e["position"])
				_mark_highlight()
				_sfx(&"wake", e["position"])
				var md: MonsterData = monsters[clampi(e.get("monster", 0), 0, monsters.size() - 1)].data
				_hud.toast(tr("Проснулся: %s!") % tr(md.display_name), Hud.COL_DANGER)
				if not md.trick_text.is_empty():
					_hud.toast(tr(md.trick_text), Hud.COL_LAMP)
			&"tune":
				if e["on"]:
					_sfx(&"tune", e["position"], -2.0)
			&"dash":
				_sfx(&"dash", e["position"], -3.0)
			&"left":
				EventBus.monster_left.emit(e["position"])
				_sfx(&"leave", e["position"], -6.0)
				_hud.toast(tr("Стало тихо. Оно ушло."), Hud.COL_OK)
			&"caught":
				EventBus.mover_caught.emit(e["mover"], e["position"])
				_mark_highlight()
				_sfx(&"catch", e["position"], Sfx.volume_for_noise(10.0))
				EventBus.money_changed.emit(sim.money)
				if e["fine"] > 0:
					_popup(e["position"] + Vector2(0, -40), "-$%d" % e["fine"], Hud.COL_DANGER)


## Client side: the host ended the shift.
func finish_from_host(won: bool, awards: Array = []) -> void:
	if not over:
		_host_awards.assign(awards)
		_finish(won)


func _finish(won: bool) -> void:
	over = true
	if net != null:
		net.send_end(won)
	var r := ShiftResult.new()
	r.house_id = house.id
	r.won = won
	r.money = sim.money
	r.max_money = house.max_money()
	r.delivered_count = sim.delivered_count()
	r.total_count = sim.items.size()
	r.time = house.shift_duration - time_left
	for ms: MonsterSim in monsters:
		r.stuns += ms.catches
		r.wakes += ms.wakes
	r.stumbles = bob.stumbles if bob != null else 0
	for it: ItemState in sim.items:
		r.items.append({
			"id": it.data.id, "name": it.data.display_name, "delivered": it.delivered,
			"integrity": it.integrity, "value": it.data.delivered_value(it.integrity) if it.delivered else 0,
		})
	r.stars = ShiftResult.compute_stars(r.money, r.max_money, GameManager.balance.star_thresholds)
	if net == null or net.is_host:
		r.awards = Awards.compute(sim.movers, seat_names())
	else:
		r.awards = _host_awards
	GameManager.last_replay = _highlight if not _highlight.is_empty() else _replay_clip_now()
	EventBus.shift_ended.emit(r)
	_hud.toast(tr("Всё в фургоне") if won else tr("Рассвет застал вас"), Hud.COL_LAMP)
	# A short beat on the final scene, then the results screen.
	get_tree().create_timer(1.6).timeout.connect(GameManager.show_results)


func _refresh_hud() -> void:
	_hud.set_money(sim.money, house.max_money())
	_hud.set_time(time_left, house.shift_duration)
	_hud.set_monster(awake_count() > 0)
	var colors: Array[Color] = []
	var done: Array[bool] = []
	for it: ItemState in sim.items:
		colors.append(it.data.color)
		done.append(it.delivered)
	if _hud_items_changed(done):
		_hud.set_items(colors, done)
	if sim.rack != null:
		var names: PackedStringArray = []
		for t: ToolData in sim.rack.tools_of(player.id):
			names.append(tr(t.display_name))
		_hud.set_gear(names, sim.rack.max_per_mover)


func _hud_items_changed(done: Array[bool]) -> bool:
	if done == _last_done:
		return false
	_last_done = done.duplicate()
	return true


func _popup(at: Vector2, text: String, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", 20)
	l.add_theme_color_override(&"font_color", color)
	l.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override(&"outline_size", 4)
	l.position = at + Vector2(-20, -50)
	add_child(l)
	var tw: Tween = l.create_tween()
	tw.tween_property(l, ^"position:y", l.position.y - 46.0, 1.5)
	tw.parallel().tween_property(l, ^"modulate:a", 0.0, 1.5)
	tw.tween_callback(l.queue_free)


func _draw_hints() -> void:
	if over or not replay_clip.is_empty():
		return
	for m: MoverState in local_players:
		if m.item == null and m.present:
			_draw_hint(m)


## Ring + key over the nearest free grip a player can take, or the van hook
## in front of them (take a tool / hang one back).
func _draw_hint(m: MoverState) -> void:
	var base: Color = PLAYER_COLORS[m.id % PLAYER_COLORS.size()]
	var font: Font = ThemeDB.fallback_font
	var found: Vector2i = sim.nearest_free_grip(m, GameManager.balance.grip_hint_radius)
	if found.x < 0:
		var hook: int = sim.rack.hook_near(m.pos, GameManager.balance.rack_reach, m.id) if sim.rack != null else -1
		if hook < 0:
			return
		var t: ToolData = sim.rack.tools[hook]
		var text: String
		if sim.rack.holders[hook] == m.id:
			text = tr("E — повесить: %s") % tr(t.display_name)
		elif sim.rack.count_of(m.id) >= sim.rack.max_per_mover:
			text = tr("Руки заняты: не больше %d") % sim.rack.max_per_mover
		else:
			text = tr("E — взять: %s") % tr(t.display_name)
		var at: Vector2 = sim.rack.spots[hook] + Vector2(0, RackView.HOOK_Y - 40)
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12.0
		_hints.draw_rect(Rect2(at + Vector2(-w * 0.5, -16), Vector2(w, 22)), Color(0.035, 0.05, 0.11, 0.85))
		_hints.draw_string(font, at + Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_CENTER, w, 13, base)
		return
	var p: Vector2 = sim.grip_pos(sim.items[found.x], found.y)
	var pulse: float = 1.0 + sin(Time.get_ticks_msec() * 0.006) * 0.12
	var reach: bool = sim.nearest_free_grip(m, GameManager.balance.grab_radius).x >= 0
	var c: Color = base if reach else Color(base, 0.45)
	_hints.draw_arc(p, 15.0 * pulse, 0.0, TAU, 24, c, 2.5)
	_hints.draw_rect(Rect2(p + Vector2(-9, -42), Vector2(18, 18)), Color(0.035, 0.05, 0.11, 0.85))
	_hints.draw_string(font, p + Vector2(-9, -28), "E", HORIZONTAL_ALIGNMENT_CENTER, 18, 13, c)


## Step treads along every staircase line (placeholder art).
func _draw_stair_steps() -> void:
	for line: Line2D in _lines(self, ^"Stairs"):
		var pts: PackedVector2Array = _points(self, line)
		for i: int in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var steps: int = maxi(1, roundi(absf(b.y - a.y) / 18.0))
			for k: int in steps:
				var p: Vector2 = a.lerp(b, (k + 0.5) / steps)
				var w: float = absf(b.x - a.x) / steps
				_stairs.draw_rect(Rect2(p.x - w * 0.5, p.y - 2, w + 0.5, 6), Color(0.54, 0.38, 0.27))


func _exit_tree() -> void:
	NoiseManager.end_shift()
	for peer: int in _voices:
		VoiceService.unregister_speaker(peer)


## Positions of a group of Marker2D children, in house space.
func _markers(path: NodePath) -> PackedVector2Array:
	var out := PackedVector2Array()
	for m: Node in get_node(path).get_children():
		if m is Marker2D:
			out.append((m as Marker2D).position)
	return out


## Every loud sound shows a ring, so players see who gave them away.
func _on_noise_emitted(amount: float, at: Vector2, loud: bool, kind: StringName) -> void:
	# Monsters that hunt sounds hear where they come from (host decides).
	if net == null or net.is_host:
		for ms: MonsterSim in monsters:
			ms.hear(amount * ms.data.hearing(kind), at)
	if not loud or amount < GameManager.balance.ring_min_noise:
		return
	_spawn_ring(at, amount)
	recorder.add_fx(&"ring", at, amount)


func _spawn_ring(at: Vector2, amount: float) -> void:
	var ring := NoiseRing.new()
	ring.power = amount
	ring.position = at
	_overlay.add_child(ring)


func _on_house_creaked(at: Vector2) -> void:
	_sfx(&"creak", at, Sfx.volume_for_noise(house.creak_noise(house.shift_duration - time_left)))
	if house.shift_duration - time_left > house.first_creak_time:
		_hud.toast(tr("Где-то в доме скрипнуло…"), Hud.COL_LAMP)


func _on_menu() -> void:
	get_tree().paused = false
	if net != null or GameManager.mode == GameManager.Mode.ONLINE:
		GameManager.leave_online()
	else:
		GameManager.go_to_menu()


## Gear rack right behind the van: the tools the company loaded, one hook each.
func _build_rack(zone: Control) -> void:
	var list: Array[ToolData] = []
	for id: String in GameManager.van_tool_ids:
		var t: ToolData = GameManager.catalog.tool_by_id(StringName(id))
		if t != null:
			list.append(t)
	if list.is_empty():
		return
	sim.rack = ToolRack.new()
	var from_x: float = zone.global_position.x + zone.size.x + RACK_GAP
	sim.rack.setup(list, from_x, from_x + RACK_SPACING * (list.size() + 1), sim.respawn_point.y,
		GameManager.balance.max_tools_per_mover)
	var view := RackView.new()
	view.name = "Rack"
	_actors.add_child(view)
	_actors.move_child(view, 0)
	view.setup(sim.rack)


## Monsters for this crew (host/solo decide; clients and replays follow), each
## with a body view under the fog and eyes above it. Only the first one has
## sleeping eyes in the attic.
func _build_monsters(replaying: bool, players: int) -> void:
	var kinds: Array[MonsterData] = house.monsters_for(99)
	var count: int = house.monsters_for(players).size()
	if replaying:
		count = Replay.monster_count(replay_clip)
	elif net != null and not net.is_host:
		count = GameManager.shift_monsters
	count = clampi(count, 1, kinds.size())
	GameManager.shift_monsters = count
	var sleep_at: Vector2 = ($AtticEyes as Marker2D).position
	for i: int in count:
		var ms := MonsterSim.new(kinds[i], sim, nav, i)
		monsters.append(ms)
		var body := MonsterView.new()
		body.name = "MonsterBody%d" % i
		_actors.add_child(body)
		# Behind the movers and items, in front of the rack.
		_actors.move_child(body, 1 if sim.rack != null else 0)
		body.setup(ms, _fog, MonsterView.Mode.BODY, sleep_at if i == 0 else Vector2.INF)
		var eyes := MonsterView.new()
		eyes.name = "MonsterEyes%d" % i
		_overlay.add_child(eyes)
		eyes.setup(ms, _fog, MonsterView.Mode.EYES, sleep_at if i == 0 else Vector2.INF)


func awake_count() -> int:
	var n: int = 0
	for ms: MonsterSim in monsters:
		if ms.active:
			n += 1
	return n


func _nearest_awake(at: Vector2) -> MonsterSim:
	var best: MonsterSim = null
	for ms: MonsterSim in monsters:
		if ms.active and (best == null or ms.body.pos.distance_to(at) < best.body.pos.distance_to(at)):
			best = ms
	return best
