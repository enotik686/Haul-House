class_name House
extends Node3D
## Scene side of a shift. Builds the house from HouseData.layout (sim surfaces
## plus the 3D diorama), runs CarrySim at the physics rate, feeds it player
## input, turns sim events into EventBus signals, sounds and effects, runs the
## monsters (MonsterSim), the fog of war and the shift clock. All gameplay
## rules live in the pure sims; this node only wires them.
##
## Expected children (scenes/house/house.tscn): Hud. Everything else is built
## here: Diorama (rooms, yard, van, sky, camera), Actors (characters, items,
## monsters, the gear rack), Hints.

## Seconds after a fail before its replay clip is cut.
const HIGHLIGHT_AFTER: float = 1.5
## A hit this bad (integrity %) is a highlight.
const BIG_DAMAGE: float = 15.0
## Pause at the end of the replay before it loops.
const REPLAY_PAUSE: float = 1.0
## Voice gain between two players who both carry a radio, anywhere in the house.
const RADIO_GAIN: float = 0.85
## Gear rack: gap after the van and distance between hooks.
const RACK_GAP: float = 30.0
const RACK_SPACING: float = 38.0
## Shared camera on one screen: players this far apart (house px) zoom it out, to this.
const COUCH_SPREAD: float = 900.0
const COUCH_MIN_ZOOM: float = 0.5
## Player colors by seat: blue, red, yellow, violet (green is Bob's).
const PLAYER_COLORS: Array[Color] = [Color(0.31, 0.63, 1.0), Color(1.0, 0.37, 0.43), Color(1.0, 0.82, 0.3), Color(0.72, 0.5, 1.0)]

## Used when the scene is run directly (F6 / MCP) without GameManager.
@export_file("*.tres") var fallback_house: String = "res://resources/houses/family_house.tres"

var house: HouseData
var layout: HouseLayout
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
var _bob_view: Character3D
var time_left: float = 0.0
var over: bool = false
## Network glue; null in solo.
var net: NetShift
## Dev/test hook: when valid, called as autopilot.call(self, delta) every physics
## step instead of reading Input for the local player.
var autopilot: Callable
var diorama: Diorama
var _last_done: Array[bool] = []
## Character view per mover (index = mover id).
var _views: Array[Character3D] = []
var _monster_views: Array[Monster3D] = []
var _room_centers: PackedVector2Array = PackedVector2Array()
var _item_views: Array[Item3D] = []
## Remote players' voices by peer id (network shifts only).
var _voices: Dictionary[int, VoiceSpeaker] = {}
## Rolling record of the shift for the auto replay.
var recorder := Replay.new()
## When set before _ready, the house plays this clip instead of a live shift.
var replay_clip: Dictionary = {}
## Dev (tools/house_tour.gd): every room lit, to look the house over.
var debug_lit_all: bool = false
## The ghost's prank toast waits this long between two.
var _prank_toast_ready: float = 0.0
## A 9:16 video render: frame the highlight spot tightly instead of the player.
var vertical_frame: bool = false
var _highlight: Dictionary = {}
var _highlight_at: float = -1.0
## Who is to blame for the highlight (see _mark_highlight), kept in the clip.
var _hl_blame: Dictionary = {}
## Interest of the kept highlight and of the one being captured.
var _highlight_score: float = -1.0
var _pending_score: float = 0.0
## Clips saved with the clip key this shift.
var _clips_saved: int = 0
## Replay titles: the arrow over where it happened.
var _replay_arrow: Label3D
var _elapsed: float = 0.0
## Play-test counters for ShiftResult.playtest (Phase 15 telemetry).
var _playtest: Dictionary = {"hits": 0, "corner_drops": 0, "wakes": []}
var _replay_t: float = 0.0
var _replay_frame: int = -1
## Awards computed by the host (clients show these).
var _host_awards: Array[Dictionary] = []
var _zoom: float = 1.0
var _actors: Node3D
var _hints: Array[Label3D] = []
var _van_label: Label3D
## The shift clock on the van's side: red LED digits, seen from the yard.
var _van_clock: Label3D
## The camera's special moves (intro, outro, shake, cuts).
var director: CameraDirector
## Dawn outro: delivered items riding on the van, and how far it has driven.
var _cargo: Array[Node3D] = []
var _van_drive: float = 0.0
## The screen flash (catch, big falls), fading out.
var _flash: float = 0.0
## Music layers and the house ambience.
var music: MusicDirector
## Seconds the local player's emote still shows.
var _emote_left: float = 0.0
var _bob_emote_left: float = 0.0
## The loudest the house got this shift (for the client's review).
var _peak_noise: float = 0.0
## The host keeps one vote per human mover at the van. Local hold progress is
## presentation/input only; a remote peer cannot choose another mover's vote.
var _departure_ready: Dictionary[int, bool] = {}
var _departure_hold: Dictionary[int, float] = {}
var _departure_sent: Dictionary[int, float] = {}
var _controls_status: String = ""
## The house fights back (Phase 15A.3): the shift's deck of house events.
var house_events: HouseEvents
## Its outage, if the house has one (lights and walking in the dark).
var power: PowerGrid
var _fuse_view: FuseBox3D
## A sign over each event's spot while it is on (index = runner).
var _event_marks: Array[Label3D] = []
## The hidden false-loot item (FalseLoot), -1 = the house has no such event.
var _decoy_id: int = -1
## Host: remote movers holding E at an event spot (from their "fix" messages).
var _remote_fix: Dictionary[int, bool] = {}
## Client: what we last told the host about holding E at an event spot.
var _fix_sent: bool = false
## The night gets worse: every wake lowers the next wake threshold by this
## much (host; clients get it in snapshots) and makes monsters faster.
var wake_drop: float = 0.0
var _wakes_total: int = 0
## Monster speed at the start of this shift (later weeks are harder).
var _base_rage: float = 1.0
var _week_line: String = ""
## The kind of night (GameManager.night; null = plain) and the thunder clock.
var night: NightData
var _thunder_t: float = 20.0
## The final rush before dawn: 0 = not yet, 1 = warned, 2 = on.
var rush: int = 0
## Rooms whose lamp flickers (an ambush is coming out there): room -> seconds.
var _flicker_rooms: Dictionary[int, float] = {}

@onready var _hud: Hud = $Hud


func _ready() -> void:
	_hud.screen_labels.root = self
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
	layout = house.layout
	var balance: GameBalance = GameManager.balance
	var surfaces: WalkSurfaces = layout.build_surfaces()
	sim = CarrySim.new(balance, surfaces)
	sim.delivery_zone = layout.delivery_zone()
	sim.respawn_point = layout.spawn_point()
	sim.fall_limit_y = layout.floor_y[0] + balance.fall_limit
	sim.hides = layout.hide_spots().duplicate(true)
	night = GameManager.night
	if night != null:
		sim.pay_mul = night.pay_mul

	diorama = Diorama.new()
	diorama.name = "Diorama"
	add_child(diorama)
	diorama.build(layout)
	diorama.plaque(tr(house.display_name), house.accent)
	director = CameraDirector.new(diorama, layout)
	recorder.length = balance.replay_seconds
	_actors = Node3D.new()
	_actors.name = "Actors"
	add_child(_actors)

	for i: int in house.items.size():
		var state: ItemState = sim.add_item(house.items[i], house.item_positions[i])
		state.lane = house.item_lanes[i] if i < house.item_lanes.size() else 0
		state.home_lane = state.lane
		var view := Item3D.new()
		view.name = "Item%d_%s" % [i, house.items[i].id]
		view.diorama = diorama
		_actors.add_child(view)
		view.setup(state)
		_item_views.append(view)

	_add_treasure()
	_add_rarity()
	_decoy_id = _add_decoy()
	_build_rack()
	_build_events()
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
		_bob_view = Character3D.new()
		_bob_view.diorama = diorama
		_bob_view.name = "Bob"
		_actors.add_child(_bob_view)
		_bob_view.setup(bob_body, balance.bot.color, tr(balance.bot.display_name))
		_bob_view.set_outfit(Outfit.decode(balance.bot.outfit))

	_build_hides()
	# Offline the mic is only measured: a scream is a noise (see _voice_noise).
	if net == null and replay_clip.is_empty():
		VoiceService.listen(true)
	# A night with the fuses out from the start.
	if night != null and night.start_outage and power != null:
		power.forced = true
		power.armed = true
	_build_monsters(replaying, peers.size())
	if bob != null:
		bob.monsters = monsters
		bob.house_events = house_events
	_week_difficulty()
	if replaying:
		NoiseManager.reset()
	else:
		if net == null or net.is_host:
			NoiseManager.begin_shift(house, layout.room_centers())
			if night != null:
				NoiseManager.model.decay_per_sec *= night.noise_decay_mul
		else:
			NoiseManager.reset()
		EventBus.house_creaked.connect(_on_house_creaked)
	_build_hints()

	_hud.resume_pressed.connect(func() -> void: _hud.show_pause(false))
	_hud.menu_pressed.connect(_on_menu)
	if not replaying:
		GameManager.last_clip_path = ""
	time_left = house.shift_duration
	_refresh_hud()
	_update_view(0.0)
	if replaying:
		_hud.set_status(tr("ВИДЕОПОВТОР — досрочный отъезд") if replay_clip.get("outcome", "") == "early" else tr("ВИДЕОПОВТОР — последние секунды перед провалом"))
		_replay_titles()
		return
	# The keys: a small column bottom right (walking needs no telling).
	var keys := PackedStringArray()
	if local_players.size() > 1:
		keys.append_array([tr("Игрок 1: E — взять, Пробел — прыжок, колесо — темп"), tr("Игрок 2: Enter — взять, правый Ctrl — прыжок, PgUp/PgDn — темп")])
	else:
		keys.append_array([tr("E — взять"), tr("Пробел — прыжок"), tr("Колесо — темп")])
		if bob != null:
			keys.append(tr("Q — позвать Боба"))
	keys.append_array([tr("T — эмоции"), tr("Z — метка"), tr("ПКМ — камера"), tr("СКМ — сброс камеры"), tr("F8 — клип"), tr("Esc — пауза")])
	_hud.set_controls(keys)
	_controls_status = ""
	# Later weeks say how much harder it got instead of the plain opener.
	if _week_line.is_empty():
		_start_toast(tr("Вывезите всё до рассвета. Тихо!"))
	else:
		_start_toast(_week_line, Hud.COL_LAMP)
	if GameManager.selected_order != null:
		_start_toast(tr("Заказ клиента: %s (+$%d)") % [tr(GameManager.selected_order.text), GameManager.selected_order.bonus], Hud.COL_OK)
	if not house.rule_text.is_empty():
		_start_toast(tr(house.rule_text), Hud.COL_LAMP)
	if bob != null:
		_start_toast(tr("Боб ходит медленно: сбавь темп колёсиком мыши, иначе его угол упадёт"), Hud.COL_MUTE)
	music = MusicDirector.new()
	music.name = "Music"
	add_child(music)
	music.start(house.ambience)
	_update_stats()
	if not GameManager.skip_intro:
		_start_intro()
	GameManager.skip_intro = false
	_opening = false


## The shift intro: the camera flies around the house as its windows go dark,
## the title card names the house, its rule and what lives in it.
func _start_intro() -> void:
	var seconds: float = GameManager.balance.intro_seconds
	director.start_intro(seconds)
	var lines := PackedStringArray()
	if not house.rule_text.is_empty():
		lines.append(tr(house.rule_text))
	var names := PackedStringArray()
	for ms: MonsterSim in monsters:
		if not names.has(tr(ms.data.display_name)):
			names.append(tr(ms.data.display_name))
	lines.append(tr("В доме: %s") % ", ".join(names))
	if night != null and night.id != &"plain":
		lines.append(tr("Ночь: %s — %s") % [tr(night.display_name), tr(night.description)])
	_hud.show_title(tr(house.display_name), lines, house.accent, 1.3, seconds - 3.2)


## Mouse wheel) (or -/=, d-pad): the walking pace. Carrying with someone means
## walking in step, so the pace is the thing to agree on.
## Degrees the camera turns per pixel of mouse drag (right button held).
const CAM_TURN: float = 0.12

func _unhandled_input(event: InputEvent) -> void:
	if replay_clip.is_empty() and event.is_action_pressed(&"clip"):
		_save_clip()
		get_viewport().set_input_as_handled()
		return
	var press: bool = event.is_pressed() and not event.is_echo() \
			and (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton)
	# Right mouse button held: look around a little; middle button: back.
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0 and diorama != null:
		var mm: InputEventMouseMotion = event
		diorama.turn_camera(-mm.relative.x * CAM_TURN, mm.relative.y * CAM_TURN)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_MIDDLE and event.is_pressed() and diorama != null:
		diorama.reset_camera()
		get_viewport().set_input_as_handled()
		return
	if director != null and director.intro_active() and press:
		director.skip_intro()
		_hud.hide_title()
		get_viewport().set_input_as_handled()
		return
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
			_update_stats()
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
	elif not director.intro_active():
		for i: int in local_players.size():
			_read_input(local_players[i], _prefixes[i])
	if bob != null:
		if Input.is_action_just_pressed(&"call_bot"):
			bob.summon()
		bob.think(delta)
	# Fear of whatever is awake close by (every machine: stamina is simulated
	# by whoever moves the mover).
	for m: MoverState in sim.movers:
		m.fear = 0.0
		for ms: MonsterSim in monsters:
			m.fear = maxf(m.fear, ms.fear_of(m))
		# Together it is less scary.
		if m.fear > 0.0 and _has_mate_near(m):
			m.fear *= GameManager.balance.together_fear_mul
	# The charm tune overrides the feet of movers near a playing monster.
	for ms: MonsterSim in monsters:
		ms.apply_charm()
	if power != null:
		sim.dark_walk_mul = power.walk_mul()
	sim.step(delta)
	var authority: bool = net == null or net.is_host
	if authority:
		for ms: MonsterSim in monsters:
			ms.step(delta, NoiseManager.level)
		_separate_monsters()
		# A noise peak wakes the next sleeping monster (one per peak).
		var peak: float = NoiseManager.model.take_peak()
		for ms: MonsterSim in monsters:
			if ms.can_wake(peak, wake_drop):
				ms.wake(layout.room_centers(), layout.room_lanes())
				# Waking takes the edge off: noise drops so players get a chance.
				NoiseManager.set_level(ms.data.noise_after_wake)
				break
		# Catches release items inside sim, so both lists go out after both steps.
		dispatch(sim.events)
		for ms: MonsterSim in monsters:
			dispatch(ms.events)
		_voice_noise(delta)
		_step_events(delta)
		_shouts()
		_final_rush()
		_high_fives()
		_thunder(delta)
	elif house_events != null:
		_client_fix()
	if bob != null:
		dispatch(bob.events)
	if net != null:
		net.post_step(delta)
	_elapsed += delta
	_peak_noise = maxf(_peak_noise, NoiseManager.level)
	recorder.record(delta, sim, monsters, NoiseManager.level, time_left, house_events.pack() if house_events != null else PackedFloat32Array())
	if _highlight_at >= 0.0 and _elapsed >= _highlight_at:
		if _pending_score >= _highlight_score:
			_highlight = _replay_clip_now()
			_highlight_score = _pending_score
		_highlight_at = -1.0
	if _step_departure(delta):
		return
	if not authority:
		# Clients get the clock and the end of the shift from the host.
		return

	# Everyone out cold (Bob too): nobody is left to drag anyone to the van.
	if _crew_out():
		_hud.toast(tr("Всю бригаду вырубило"), Hud.COL_DANGER)
		_finish(false)
		return
	# The clock waits for the intro.
	if not director.intro_active():
		time_left = maxf(0.0, time_left - delta)
	EventBus.shift_time_changed.emit(time_left)
	if sim.all_delivered():
		_finish(true)
	elif time_left <= 0.0:
		_finish(false)


func _process(delta: float) -> void:
	_update_view(delta)
	_update_event_view()
	_emotes(delta)
	_update_voices()
	if music != null:
		music.noise = NoiseManager.level
		music.monster_awake = awake_count() > 0
		var talk: float = VoiceService.local_level if net != null else 0.0
		for peer: int in _voices:
			talk = maxf(talk, _voices[peer].level * _voices[peer].gain)
		music.talking = talk > 0.1
	if _bob_view != null:
		_bob_view.bubble = tr(bob.bubble) if not bob.bubble.is_empty() else ""
	_update_hints()
	_helper_marks()
	_separate_views()
	_flush_start_toasts()
	_try_ping()
	_refresh_hud()


## A line over a mover's head (mishaps).
func _say(mover_id: int, text: String, time: float) -> void:
	var all: Array = _views.duplicate()
	if _bob_view != null:
		all.append(_bob_view)
	for v: Character3D in all:
		if v != null and v.mover != null and v.mover.id == mover_id:
			v.say(text, time)


## Fog of war, cutaway and camera: rooms with somebody in them light up; the
## camera follows the local player (the middle of two on one screen, the
## monster while knocked out) and looks into the row they are in.
func _update_view(delta: float) -> void:
	var lit := PackedInt32Array()
	for m: MoverState in sim.movers:
		if m.present:
			var r: int = layout.room_at(m.pos, m.lane)
			if r >= 0 and not lit.has(r):
				lit.append(r)
	var watched: MonsterSim = _nearest_awake(player.pos) if player.stun > 0.0 else null
	var focus_p: Vector2 = player.pos
	var focus_lane: float = player.lane
	if watched != null:
		focus_p = watched.body.pos
		focus_lane = watched.body.lane
		var wr: int = layout.room_at(watched.body.pos, watched.body.lane)
		if wr >= 0 and not lit.has(wr):
			lit.append(wr)
	var zoom: float = 1.0
	if local_players.size() > 1:
		var box := Rect2(local_players[0].pos, Vector2.ZERO)
		focus_lane = 0.0
		for m: MoverState in local_players:
			box = box.expand(m.pos)
			focus_lane = maxf(focus_lane, m.lane)
		focus_p = box.get_center()
		zoom = clampf(COUCH_SPREAD / maxf(box.size.x, box.size.y * 1.8 + 1.0), COUCH_MIN_ZOOM, 1.0)
	if not replay_clip.is_empty():
		# The replay leans in slowly, like a TV replay.
		zoom *= 1.0 + 0.3 * clampf(_replay_t / maxf(Replay.duration(replay_clip), 0.1), 0.0, 1.0)
		var where: Array = replay_clip.get("where", [])
		if vertical_frame and where.size() == 3:
			focus_p = focus_p.lerp(Vector2(where[0], where[1]), 0.6)
			zoom *= 1.35
	_zoom = lerpf(_zoom, zoom, minf(1.0, delta * 3.0)) if delta > 0.0 else zoom
	var dawn: float = 0.0
	if house.shift_duration > 0.0:
		dawn = clampf((1.0 - time_left / house.shift_duration - 0.55) / 0.45, 0.0, 1.0)
	_dim_lights()
	var eyes_on := PackedVector3Array()
	for m: MoverState in sim.movers:
		if m.present:
			eyes_on.append(View3D.world(m.pos, m.lane))
	diorama.watch(eyes_on)
	if director.intro_active():
		lit = director.intro_lit_rooms()
	if debug_lit_all:
		lit = PackedInt32Array(range(layout.rooms.size()))
	dawn = maxf(dawn, director.outro_progress())
	var focus: Vector3 = View3D.world(focus_p, focus_lane)
	diorama.update(delta if delta > 0.0 else 10.0, lit, focus, focus_lane, dawn, _zoom)
	# Doors swing open for whoever walks up to them (movers and monsters).
	var bodies := PackedVector3Array()
	for m: MoverState in sim.movers:
		if m.present:
			bodies.append(Vector3(View3D.m(m.pos.x), -View3D.m(m.pos.y), View3D.depth_z(m.lane, m.depth)))
	for ms: MonsterSim in monsters:
		if ms.active:
			bodies.append(View3D.world(ms.body.pos, ms.body.lane))
	diorama.update_doors(bodies, delta)
	director.apply(delta)
	_danger_vignette()
	_drive_van(delta)
	_van_label.visible = player.item != null


## The Mistress (MonsterData.light_kill_radius) dims the lamps of rooms near
## her and the flashlights of movers near her.
func _dim_lights() -> void:
	if _room_centers.is_empty():
		_room_centers = layout.room_centers()
	for i: int in _views.size():
		_views[i].torch_scale = 1.0
	# Something next door: an awake monster in a room beside a lit one makes
	# that room's lamp shiver (dread, and a warning).
	for ms: MonsterSim in monsters:
		if not ms.active or ms.mood == MonsterSim.Mood.LURK or ms.data.tidy:
			continue
		var mr: int = layout.room_at(ms.body.pos, ms.body.lane)
		if mr < 0:
			continue
		for r: int in layout.rooms.size():
			if layout.rooms_adjacent(mr, r):
				diorama.dim_room(r, 0.8)
	# An ambush about to come out: that room's lamp flickers.
	for fr: int in _flicker_rooms.keys():
		_flicker_rooms[fr] -= get_process_delta_time()
		if _flicker_rooms[fr] <= 0.0:
			_flicker_rooms.erase(fr)
		else:
			diorama.flare_room(fr)
	if power != null:
		diorama.power_light = power.light()
		# The warning: every lamp in the house flickers (dim_room values < 1 flicker).
		if power.state == HouseEvent.State.WARNING:
			for r: int in layout.rooms.size():
				diorama.dim_room(r, 0.6)
	for ms: MonsterSim in monsters:
		if not ms.active or ms.data.light_kill_radius <= 0.0:
			continue
		for r: int in _room_centers.size():
			diorama.dim_room(r, ms.light_scale(_room_centers[r], layout.rooms[r].lane))
		for v: Character3D in _views:
			if v.mover != null:
				v.torch_scale = minf(v.torch_scale, ms.light_scale(v.mover.pos, v.mover.lane))


## Adds a mover for one more player (start of a shift or a drop-in) with its view.
func add_seat(named: bool = true) -> MoverState:
	var i: int = sim.movers.size()
	var m: MoverState = sim.add_mover(sim.respawn_point + Vector2(-45.0 * i, 0.0))
	var view := Character3D.new()
	view.name = "Player%d" % (i + 1)
	view.diorama = diorama
	_actors.add_child(view)
	view.setup(m, PLAYER_COLORS[i % PLAYER_COLORS.size()], tr("Игрок %d") % (i + 1) if named else "")
	view.set_outfit(Outfit.DEFAULT)
	_views.append(view)
	return m


func _has_radio(m: MoverState) -> bool:
	return m.tool != null and m.tool.voice_everywhere


## Host/solo: talking is a noise for monsters that hear voices (MonsterData.
## voice_noise_per_sec), and always for a radio (ToolData.voice_noise_min_per_sec);
## a scream (GameBalance.scream_level) is a noise for the whole house, offline
## too (the mic is only measured then, VoiceService.listen).
func _voice_noise(delta: float) -> void:
	for i: int in sim.movers.size():
		var m: MoverState = sim.movers[i]
		if not m.present or (net == null and m != player):
			continue
		var level: float = VoiceService.local_level if m == player else 0.0
		var peer: int = net.seats[i] if net != null and i < net.seats.size() else 0
		if net != null and _voices.has(peer):
			level = _voices[peer].level
		if level <= 0.05:
			continue
		var rate: float = 0.0
		for ms: MonsterSim in monsters:
			rate = maxf(rate, ms.data.voice_noise(level))
		if m.tool != null:
			rate = maxf(rate * m.tool.voice_noise_mul, m.tool.voice_noise_min_per_sec * level)
		if level >= GameManager.balance.scream_level:
			rate = maxf(rate, GameManager.balance.scream_noise_per_sec)
		if rate > 0.0:
			m.noise_made += rate * delta
			_noise({"amount": rate * delta, "position": m.pos, "loud": true, "kind": &"voice", "lane": m.lane, "mover": m.id})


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


## Plays a sound in the diorama and keeps it for the replay.
func _sfx(sound: StringName, at: Vector2, volume_db: float = 0.0, lane: int = 0) -> void:
	Sfx.play(self, sound, View3D.world(at, lane), volume_db)
	if replay_clip.is_empty():
		recorder.add_fx(sound, at, volume_db, lane)


## The current record as a clip, with who is who (colors, local player).
func _replay_clip_now() -> Dictionary:
	var c: Dictionary = recorder.clip(house.id)
	c["house_ref"] = HouseGenerator.ref(house)
	c["rarity"] = String(GameManager.rarity.id) if GameManager.rarity != null and replay_clip.is_empty() else str(replay_clip.get("rarity", ""))
	var colors: Array[String] = []
	var outfits: Array[String] = []
	var views: Array[Character3D] = _views.duplicate()
	if _bob_view != null:
		views.append(_bob_view)
	for v: Character3D in views:
		colors.append(v.color.to_html())
		outfits.append(Outfit.encode(v.outfit_ids))
	c["colors"] = colors
	c["outfits"] = outfits
	c["names"] = Array(seat_names())
	c["local"] = player.id
	for k: String in _hl_blame:
		c[k] = _hl_blame[k]
	return c


func _clip_movers() -> int:
	var fr: Array = replay_clip.get("frames", [])
	return 0 if fr.is_empty() else floori(PackedFloat32Array(fr[0]["m"]).size() / float(int(replay_clip.get("mf", 9))))


## Replay mode: seat colors from the clip, camera on the recorded local player.
func _setup_replay() -> void:
	var colors: Array = replay_clip.get("colors", [])
	var outfits: Array = replay_clip.get("outfits", [])
	var names: Array = replay_clip.get("names", [])
	for i: int in _views.size():
		if i < colors.size():
			_views[i].color = Color.html(colors[i])
		if i < outfits.size():
			_views[i].set_outfit(Outfit.decode(outfits[i]))
		if i < names.size():
			_views[i].display_name = names[i]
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
		var lane: int = int(fx[4]) if fx.size() > 4 else 0
		if fx[0] == "ring":
			Fx3D.ring(_actors, View3D.world(at, lane), fx[3])
		elif String(fx[0]).begins_with("debris:"):
			var idx: int = int(String(fx[0]).get_slice(":", 1))
			if idx >= 0 and idx < sim.items.size():
				_debris(idx, fx[3])
		else:
			Sfx.play(self, StringName(fx[0]), View3D.world(at, lane), fx[3])
	_replay_frame = info["frame"]
	if _replay_arrow != null:
		_replay_arrow.modulate.a = 1.0 if fmod(_replay_t, 0.8) < 0.55 else 0.4
	time_left = info["time_left"]
	NoiseManager.set_level(info["noise"])
	if house_events != null:
		var pw: PackedFloat32Array = info["house_events"]
		if pw.is_empty():
			# A clip from before house events: all quiet.
			pw.resize(house_events.runners.size() * HouseEvent.PACK)
			pw.fill(0.0)
		house_events.set_state(pw, sim)


## The emote key: hold for the wheel, let go to show the pick. Cosmetic only
## (MoverState.emote goes out with the net state and into replays).
func _emotes(delta: float) -> void:
	if player == null or not replay_clip.is_empty():
		return
	if _bob_emote_left > 0.0:
		_bob_emote_left -= delta
		if _bob_emote_left <= 0.0 and bob != null:
			bob.body.emote = -1
	if _emote_left > 0.0:
		_emote_left -= delta
		if _emote_left <= 0.0:
			player.emote = -1
	if over or director.intro_active():
		return
	var wheel: EmoteWheel = _hud.emote_wheel
	if Input.is_action_just_pressed(&"emote"):
		wheel.open()
	elif wheel.visible and not Input.is_action_pressed(&"emote"):
		wheel.visible = false
		if wheel.selected >= 0:
			player.emote = wheel.selected
			_emote_left = Character3D.EMOTES[wheel.selected]["time"]
			# Bob answers a hush in a whisper.
			# Bob waves back (a high five if he is close).
			if wheel.selected == WAVE_EMOTE and bob != null and bob.body.pos.distance_to(player.pos) < 300.0:
				bob.body.emote = WAVE_EMOTE
				_bob_emote_left = 1.8
			if wheel.selected == 0 and bob != null and bob.body.pos.distance_to(player.pos) < 400.0:
				bob.react("Шёпотом: понял…", 2.0)


## The clip key: the last seconds go to user://clips (watch and render them
## from the results' replay screen).
func _save_clip() -> void:
	var path: String = Replay.save(_replay_clip_now())
	if path.is_empty():
		_hud.toast(tr("Не удалось сохранить клип"), Hud.COL_DANGER)
		return
	_clips_saved += 1
	GameManager.last_clip_path = path
	_hud.toast(tr("Клип сохранён: последние %d с") % roundi(recorder.length), Hud.COL_OK)


## Host/solo: the "Сюда!" emote is a shout the monsters hear (a distraction:
## a hunter turns to whoever shouts). Emotes are synced, so this works for
## remote players too.
const SHOUT_EMOTE: int = 3
## What a mover shouts passing a box (Russian message ids).
const TOSS_LINES: PackedStringArray = ["Лови!", "Пас!", "Держи-и!"]
## What a mover blurts when a monster locks on to them (Russian message ids).
const PANIC: PackedStringArray = ["А-А-А!", "Оно меня видит!", "Мама!", "Я просто грузчик!", "Бежим!!"]
var _last_emote: Dictionary[int, int] = {}
var _horn_ready: float = 0.0

func _at_van(m: MoverState) -> bool:
	return m.lane == 0 and not m.on_stairs and absf(m.pos.x - layout.van_x()) <= GameManager.balance.departure_radius \
			and absf(m.pos.y - layout.floor_y[0]) < 40.0


func _shouts() -> void:
	for m: MoverState in sim.movers:
		var was: int = _last_emote.get(m.id, -1)
		_last_emote[m.id] = m.emote
		if m.emote == SHOUT_EMOTE and was != SHOUT_EMOTE and m.present and not m.down and _at_van(m) and _elapsed >= _horn_ready:
			# At the van the shout is the horn: much louder, from the yard (a
			# decoy: the blind hunter goes out there while the others carry).
			_horn_ready = _elapsed + GameManager.balance.horn_cooldown
			var at: Vector2 = Vector2(layout.van_x(), layout.floor_y[0])
			m.noise_made += GameManager.balance.horn_noise
			var he: Dictionary = {"type": &"horn", "position": at, "mover": m.id}
			dispatch([he])
			if net != null:
				net.forward_event(he)
			_noise({"amount": GameManager.balance.horn_noise, "position": at, "loud": true, "kind": &"impact", "lane": 0})
		elif m.emote == SHOUT_EMOTE and was != SHOUT_EMOTE and m.present and not m.down:
			m.noise_made += GameManager.balance.shout_noise
			_noise({"amount": GameManager.balance.shout_noise, "position": m.pos, "loud": true, "kind": &"voice", "lane": m.lane, "mover": m.id})


## The mover who made the most noise this shift (who woke the house).
func _loudest() -> int:
	var best: int = -1
	var most: float = 0.0
	for m: MoverState in sim.movers:
		if m.noise_made > most:
			most = m.noise_made
			best = m.id
	return best


## The replay's titles, like a sports replay: the REPLAY banner, who is to
## blame and what they did, an arrow over the spot.
func _replay_titles() -> void:
	var names: Array = replay_clip.get("names", [])
	var who: int = int(replay_clip.get("culprit", -1))
	var line: String = ""
	if who >= 0 and who < names.size():
		line = tr("Виновник: %s — %s") % [names[who], String(replay_clip.get("what", ""))]
	elif replay_clip.get("outcome", "") == "early":
		line = tr("Уехали с добычей")
	_hud.show_replay_banner(line)
	var where: Array = replay_clip.get("where", [])
	if where.size() == 3:
		_replay_arrow = Label3D.new()
		_replay_arrow.text = tr("▼ здесь")
		_replay_arrow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_replay_arrow.pixel_size = 0.004
		_replay_arrow.font_size = 44
		_replay_arrow.modulate = Hud.COL_DANGER
		_replay_arrow.outline_size = 12
		_replay_arrow.no_depth_test = true
		_replay_arrow.render_priority = 4
		_replay_arrow.position = View3D.world(Vector2(where[0], where[1]), int(where[2])) + Vector3(0, 1.3, 0.2)
		_actors.add_child(_replay_arrow)


## A fail worth replaying just happened: keep the clip a moment later, so the
## aftermath is in it too. The shift's replay is its most interesting moment
## (Replay.interest), not just the last one.
func _mark_highlight(score: float, who: int = -1, what: String = "", at: Vector2 = Vector2.INF, lane: int = 0) -> void:
	if _highlight_at < 0.0:
		_pending_score = score
		# The replay's titles: who did it, what, where.
		_hl_blame = {"culprit": who, "what": what, "where": [at.x, at.y, lane]} if at != Vector2.INF else {}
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
	var others := PackedStringArray()
	var names: PackedStringArray = seat_names()
	for peer: int in _voices:
		var vm: MoverState = _voices[peer].mover
		if vm != null and vm.id < names.size():
			others.append(names[vm.id])
	_hud.set_crew(others)


## Voice loudness per listener: distance and rooms (one wall = muffled, more
## = silence), the radio, each player's own volume, the room's echo.
func _update_voices() -> void:
	var b: GameBalance = GameManager.balance
	var my_room: int = layout.room_at(player.pos, player.lane)
	for peer: int in _voices:
		var s: VoiceSpeaker = _voices[peer]
		var m: MoverState = s.mover
		var their_room: int = layout.room_at(m.pos, m.lane)
		var near: bool = layout.rooms_adjacent(my_room, their_room)
		s.gain = VoiceMath.proximity_gain(player.pos, m.pos, my_room, their_room,
			b.voice_full_distance, b.voice_max_distance, near, b.voice_wall_gain) if m.present else 0.0
		var bus: StringName = &"VoiceMuffled" if my_room != their_room else &"Voice"
		# Radio key held and both carry a radio: heard across the whole house,
		# thin and crackly (it still leaks in the room as a normal voice).
		if m.present and s.on_radio() and _has_radio(m) and _has_radio(player) and s.gain < RADIO_GAIN:
			s.gain = RADIO_GAIN
			bus = &"VoiceRadio"
		s.gain *= SettingsManager.player_voice_gain(seat_names()[m.id] if m.id < seat_names().size() else "")
		if s.bus != bus:
			s.bus = bus
		_views[m.id].talking = s.level if s.gain > 0.0 else 0.0
	_views[player.id].talking = VoiceService.local_level if net != null else 0.0
	_room_echo(my_room)
	_hud.set_talkers(_talkers())


## The Voice bus echoes with the listener's room: a hall rings, a closet not.
func _room_echo(room: int) -> void:
	var rev: AudioEffectReverb = AudioBus.get_voice_reverb()
	if rev == null:
		return
	var width: float = layout.rooms[room].x1 - layout.rooms[room].x0 if room >= 0 else 0.0
	var k: float = clampf((width - 250.0) / 500.0, 0.0, 1.0)
	rev.room_size = lerpf(0.2, 0.75, k)
	rev.wet = lerpf(0.03, 0.22, k) if room >= 0 else 0.0


## Names of the players talking right now (the HUD's talk marks).
func _talkers() -> PackedStringArray:
	var out := PackedStringArray()
	if net == null:
		return out
	var names: PackedStringArray = seat_names()
	if VoiceService.local_level > 0.1 and player.id < names.size():
		out.append(names[player.id] + (tr(" · рация") if VoiceService.radio else ""))
	for peer: int in _voices:
		var s: VoiceSpeaker = _voices[peer]
		if s.level > 0.1 and s.mover.id < names.size():
			out.append(names[s.mover.id] + (tr(" · рация") if s.on_radio() else ""))
	return out


## Turns sim/monster events into EventBus signals, sounds, toasts and effects.
## Also called by NetShift with events forwarded from the host.
func dispatch(events: Array[Dictionary]) -> void:
	for e: Dictionary in events:
		match e["type"]:
			&"noise":
				_noise(e)
			&"thud":
				# The floor hit sounds like what the item is made of.
				var hit: int = e.get("item", -1)
				var thud: StringName = StringName("thud_" + String(sim.items[hit].data.debris)) if hit >= 0 and hit < sim.items.size() else &"thud"
				_sfx(thud, e["position"], Sfx.volume_for_noise((e["speed"] - 120.0) / 9.0), _lane_near(e["position"]))
			&"scrape":
				_sfx(&"scrape", e["position"], -8.0, _lane_near(e["position"]))
			&"spill":
				_sfx(&"spill", e["position"], -6.0, sim.items[e["item"]].lane)
				_debris(e["item"], 3.0)
			&"exhausted":
				_say(e["mover"], tr("Не могу больше…"), 2.0)
				_sfx(&"trip", e["position"], Sfx.volume_for_noise(GameManager.balance.exhausted_noise), sim.movers[e["mover"]].lane)
			&"tripped":
				_say(e["mover"], tr("Уа-а-а!"), 1.4)
				_sfx(&"trip", e["position"], Sfx.volume_for_noise(GameManager.balance.trip_noise), sim.movers[e["mover"]].lane)
				_mark_highlight(Replay.interest(&"corner_drop"), e["mover"], tr("споткнулся с грузом"), e["position"], sim.movers[e["mover"]].lane)
			&"stubbed":
				_say(e["mover"], tr("Ай, мизинчик!"), 1.6)
				_sfx(&"trip", e["position"], Sfx.volume_for_noise(GameManager.balance.stub_noise), sim.movers[e["mover"]].lane)
			&"trip":
				_sfx(&"trip", e["position"], Sfx.volume_for_noise(9.0), bob.body.lane if bob != null else 0)
			&"grab":
				var it: ItemState = sim.items[e["item"]]
				EventBus.item_grabbed.emit(e["item"], e["mover"], e["grip"])
				_sfx(&"grab", it.center, -10.0, it.lane)
			&"grab_miss":
				for ms: MonsterSim in monsters:
					ms.poke(sim.movers[e["mover"]], e["position"])
			&"bite":
				_sfx(&"catch", e["position"], 0.0, sim.movers[e["mover"]].lane)
				_hud.toast(tr("Это была не мебель!"), Hud.COL_DANGER)
			&"hum":
				_sfx(&"hum", e["position"], -8.0, _monster_lane(e))
			&"tidy":
				_hud.toast(tr("Горничная уносит на место: %s") % tr(sim.items[e["item"]].data.display_name), Hud.COL_LAMP)
			&"prank":
				_sfx(&"giggle", e["position"], -4.0, _monster_lane(e))
				if int(e.get("item", -1)) >= 0 and _prank_toast_ready < _elapsed:
					_prank_toast_ready = _elapsed + 20.0
					_hud.toast(tr("Кто-то хихикает и роняет вещи…"), Hud.COL_LAMP)
			&"stole":
				var thief_tool: ToolData = GameManager.catalog.tool_by_id(StringName(e["tool"]))
				_sfx(&"giggle", e["position"], -2.0, sim.movers[e["mover"]].lane)
				_hud.toast(tr("Призрак утащил: %s. Оно снова у фургона") % (tr(thief_tool.display_name) if thief_tool != null else "?"), Hud.COL_DANGER)
			&"release":
				EventBus.item_released.emit(e["item"], e["mover"])
			&"tossed":
				_sfx(&"whoosh", e["position"], -8.0, sim.items[e["item"]].lane)
				_say(e["mover"], tr(TOSS_LINES[randi() % TOSS_LINES.size()]), 1.2)
			&"thrown":
				_sfx(&"whoosh", e["position"], -2.0, sim.items[e["item"]].lane)
				_hud.toast(tr("%s летит в окно!") % tr(sim.items[e["item"]].data.display_name), Hud.COL_LAMP)
			&"unhook":
				_sfx(&"creak", e["position"], -4.0, sim.items[e["item"]].lane)
			&"rope":
				_sfx(&"gear", e["position"], -6.0, sim.items[e["item"]].lane)
			&"damage":
				var it: ItemState = sim.items[e["item"]]
				_playtest["hits"] += 1
				EventBus.item_damaged.emit(e["item"], e["amount"], e["integrity"])
				if e["amount"] >= BIG_DAMAGE:
					var dm: MoverState = sim._blame(it)
					_mark_highlight(Replay.interest(&"damage", it.data.price * e["amount"] / 100.0), dm.id if dm != null else -1, tr("уронил: %s") % tr(it.data.display_name), it.center, it.lane)
				Fx3D.popup(_actors, View3D.world(it.center, it.lane), "-%d%%" % roundi(e["amount"]), Hud.COL_DANGER)
				_debris(e["item"], e["amount"])
				if it.data.price * e["amount"] / 100.0 >= GameManager.balance.moment_money:
					_moment(View3D.world(it.center, it.lane))
			&"corner_drop":
				_playtest["corner_drops"] += 1
				_sfx(&"thud", e["position"], Sfx.volume_for_noise(GameManager.balance.corner_drop_noise), sim.movers[e["mover"]].lane)
				_mark_highlight(Replay.interest(&"corner_drop"), e["mover"], tr("шёл не в ногу — угол упал"), e["position"], sim.movers[e["mover"]].lane)
				var who: String = seat_names()[e["mover"]]
				_hud.toast(tr("Не в ногу! Угол упал у: %s") % who, Hud.COL_DANGER)
			&"boosted":
				_say(int(e["mover"]), tr("Хоп!"), 1.0)
				_sfx(&"whoosh", e["position"], -2.0, e["lane"])
				Fx3D.popup(_actors, View3D.world(e["position"], e["lane"]) + Vector3(0, 0.9, 0), tr("🤲 Подсадка!"), Hud.COL_OK)
				_playtest["boosts"] = int(_playtest.get("boosts", 0)) + 1
			&"tool_given":
				var giver: MoverState = sim.movers[e["mover"]]
				var taker: MoverState = sim.movers[e["target"]]
				var gt: ToolData = sim.rack.tools[e["hook"]] if sim.rack != null and int(e["hook"]) < sim.rack.tools.size() else null
				_sfx(&"gear", taker.pos + Vector2(0, -40), -4.0, taker.lane)
				_say(giver.id, tr("Держи!"), 1.2)
				_say(taker.id, tr("Спасибо!"), 1.2)
				if gt != null and (local_players.has(taker) or local_players.has(giver)):
					_hud.toast(tr("%s → %s: %s") % [seat_names()[giver.id], seat_names()[taker.id], tr(gt.display_name)], Hud.COL_OK)
			&"gear":
				var gm: MoverState = sim.movers[e["mover"]]
				_sfx(&"gear", gm.pos + Vector2(0, -40), -4.0, gm.lane)
			&"door":
				_sfx(&"grab", e["position"], -14.0, e["lane"])
			&"grip_broken":
				EventBus.grip_broken.emit(e["item"])
				var gi: ItemState = sim.items[e["item"]]
				var gb: MoverState = sim._blame(gi)
				_mark_highlight(Replay.interest(&"grip_broken"), gb.id if gb != null else -1, tr("не удержал: %s") % tr(gi.data.display_name), gi.center, gi.lane)
				_hud.toast(tr("Хватка сорвалась!"), Hud.COL_DANGER)
			&"delivered":
				var it: ItemState = sim.items[e["item"]]
				EventBus.item_delivered.emit(e["item"], e["value"])
				_sfx(&"deliver", sim.delivery_zone.get_center(), -4.0)
				EventBus.money_changed.emit(sim.money)
				_hud.toast(tr("%s в фургоне  +$%d") % [tr(it.data.display_name), e["value"]], Hud.COL_OK)
				if int(e.get("bonus", 0)) > 0:
					_hud.toast(tr("Аккуратная укладка (%s): +$%d") % [seat_names()[e["loader"]] if int(e["loader"]) < seat_names().size() else "", e["bonus"]], Hud.COL_OK)
					_playtest["loads"] = int(_playtest.get("loads", 0)) + 1
				if house_events != null:
					house_events.on_delivered(e["value"])
			&"whisper":
				_sfx(&"whisper", e["position"], -6.0, e["lane"])
			&"house_event":
				_on_house_event(e)
			&"chime":
				_sfx(sim.items[e["item"]].data.chime_kind, e["position"], Sfx.volume_for_noise(14.0), sim.items[e["item"]].lane)
				_item_views[e["item"]].chime()
				var cd: ItemData = sim.items[e["item"]].data
				if not cd.chime_toast.is_empty():
					var msg: String = tr(cd.chime_toast)
					_hud.toast(msg % tr(cd.display_name) if msg.contains("%s") else msg, Hud.COL_LAMP)
			&"woke":
				var ms: MonsterSim = monsters[clampi(e.get("monster", 0), 0, monsters.size() - 1)]
				(_playtest["wakes"] as Array).append({"monster": String(ms.data.id), "t": snappedf(house.shift_duration - time_left, 0.1)})
				EventBus.monster_woke.emit(e["position"])
				if net == null or net.is_host:
					_wakes_total += 1
					var b: GameBalance = GameManager.balance
					wake_drop = minf(house.monster.wake_noise - b.wake_min, wake_drop + b.wake_drop_per_wake)
					for rm: MonsterSim in monsters:
						rm.rage = (_base_rage + b.rage_per_wake * _wakes_total) * (b.final_rush_rage if rush == 2 else 1.0)
				if _wakes_total > 1:
					_hud.toast(tr("Дом всё злее: порог шума %d") % roundi(house.monster.wake_noise - wake_drop), Hud.COL_DANGER)
				_mark_highlight(Replay.interest(&"woke"), _loudest(), tr("разбудил дом"), e["position"], ms.body.lane)
				_sfx(&"wake", e["position"], 0.0, ms.body.lane)
				_hud.toast(tr("Проснулся: %s!") % tr(ms.data.display_name), Hud.COL_DANGER)
				if not ms.data.trick_text.is_empty():
					_hud.toast(tr(ms.data.trick_text), Hud.COL_LAMP)
			&"tune":
				if e["on"]:
					_sfx(&"tune", e["position"], -2.0, _monster_lane(e))
			&"hunt":
				var hm: MonsterSim = monsters[clampi(e.get("monster", 0), 0, monsters.size() - 1)]
				_sfx(&"growl", e["position"], 0.0, hm.body.lane)
				var prey: int = e.get("mover", -1)
				(_playtest.get_or_add("hunts", []) as Array).append(snappedf(house.shift_duration - time_left, 0.1))
				if prey >= 0 and prey < sim.movers.size():
					_say(prey, tr(PANIC[randi() % PANIC.size()]), 1.4)
				if prey >= 0 and prey < sim.movers.size() and local_players.has(sim.movers[prey]):
					_hud.toast(tr("Тебя заметили: %s! Уйди из виду или спрячься") % tr(hm.data.display_name), Hud.COL_DANGER)
			&"lost":
				var lm: MonsterSim = monsters[clampi(e.get("monster", 0), 0, monsters.size() - 1)]
				_playtest["escapes"] = int(_playtest.get("escapes", 0)) + 1
				var lost_prey: int = e.get("mover", -1)
				if lost_prey >= 0 and lost_prey < sim.movers.size() and local_players.has(sim.movers[lost_prey]):
					_hud.toast(tr("Оторвался! %s ищет наугад") % tr(lm.data.display_name), Hud.COL_LAMP)
			&"hide", &"unhide":
				var hs: int = e.get("spot", -1)
				var bush: bool = hs >= 0 and hs < sim.hides.size() and sim.hides[hs]["kind"] == &"bush"
				_sfx(&"scrape" if bush else &"creak", e["position"], -10.0, sim.movers[e["mover"]].lane)
				if e["type"] == &"hide":
					_playtest["hides"] = int(_playtest.get("hides", 0)) + 1
				if e.get("burst", false):
					_say(e["mover"], tr("Не могу больше тут сидеть!"), 1.8)
					_sfx(&"trip", e["position"], Sfx.volume_for_noise(GameManager.balance.hide_burst_noise), sim.movers[e["mover"]].lane)
			&"sniff":
				_sfx(&"sniff", e["position"], -2.0, _monster_lane(e))
				for lm2: MoverState in local_players:
					if lm2.hide == int(e.get("spot", -2)):
						_hud.toast(tr("Оно обнюхивает твоё укрытие… Не дыши — или беги!"), Hud.COL_DANGER)
			&"found":
				_playtest["found"] = int(_playtest.get("found", 0)) + 1
				_sfx(&"growl", e["position"], 2.0, _monster_lane(e))
				_hud.toast(tr("Нашли в укрытии: %s!") % seat_names()[e["mover"]] if int(e["mover"]) < seat_names().size() else tr("Нашли в укрытии!"), Hud.COL_DANGER)
			&"gave_up":
				_playtest["sniffed_out"] = int(_playtest.get("sniffed_out", 0)) + 1
				_sfx(&"leave", e["position"], -8.0, _monster_lane(e))
			&"hurt":
				var hm2: MoverState = sim.movers[e["mover"]]
				Fx3D.popup(_actors, View3D.world(hm2.pos, hm2.lane) + Vector3(0, 1.0, 0), "-%d ♥" % roundi(e["amount"]), Hud.COL_DANGER)
			&"downed":
				var dm2: MoverState = sim.movers[e["mover"]]
				_playtest["downs"] = int(_playtest.get("downs", 0)) + 1
				_sfx(&"catch", e["position"], -2.0, dm2.lane)
				_mark_highlight(Replay.interest(&"caught"), e["mover"], tr("вырубился"), e["position"], dm2.lane)
				_hud.toast(tr("%s без сознания! Донесите до рамки у фургона (E)") % seat_names()[e["mover"]], Hud.COL_DANGER)
			&"drag":
				_sfx(&"grab", e["position"], -8.0, sim.movers[e["mover"]].lane)
			&"drag_end":
				_sfx(&"thud", e["position"], -10.0, sim.movers[e["mover"]].lane)
			&"revived":
				_playtest["revives"] = int(_playtest.get("revives", 0)) + 1
				_sfx(&"deliver", e["position"], -2.0, 0)
				_say(e["mover"], tr("Я жив! Кажется…"), 2.0)
				_hud.toast(tr("%s снова на ногах") % seat_names()[e["mover"]], Hud.COL_OK)
			&"rush":
				rush = 2 if e["phase"] == &"on" else maxi(rush, 1)
				if e["phase"] == &"warn":
					_sfx(&"wake", e["position"], -8.0, 0)
					_hud.toast(tr("Скоро рассвет… Дом просыпается весь! Уезжайте или рискуйте"), Hud.COL_DANGER)
				else:
					_sfx(&"wake", e["position"], 2.0, 0)
					_hud.toast(tr("ВСЕ ПРОСНУЛИСЬ!"), Hud.COL_DANGER)
					if SettingsManager.camera_flashes:
						_flash = maxf(_flash, 0.5)
					director.shake(0.6)
			&"lurk":
				_sfx(&"scrape", e["position"], -6.0, _monster_lane(e))
			&"emerge_warn":
				var er: int = layout.room_at(e["position"], e["lane"])
				if er >= 0:
					_flicker_rooms[er] = monsters[clampi(e.get("monster", 0), 0, monsters.size() - 1)].data.emerge_warning
				_sfx(&"scrape", e["position"], -2.0, e["lane"])
				_sfx(&"growl", e["position"], -10.0, e["lane"])
			&"emerge":
				_sfx(&"growl", e["position"], 0.0, e["lane"])
				director.shake(0.3)
				# Out of the wall right next to you: a jolt.
				if player != null and View3D.world(player.pos, player.lane).distance_to(View3D.world(e["position"], e["lane"])) < 3.0:
					director.punch(View3D.world(e["position"], e["lane"]))
					if SettingsManager.camera_flashes:
						_flash = maxf(_flash, 0.45)
			&"creep":
				_sfx(&"creak", e["position"], -12.0, _monster_lane(e))
			&"horn":
				_sfx(&"horn", e["position"], 0.0, 0)
				_hud.toast(tr("Гудок! Всё, что слышит, идёт к фургону"), Hud.COL_LAMP)
			&"mutter":
				var mi: int = clampi(e.get("monster", 0), 0, monsters.size() - 1)
				var lines: PackedStringArray = monsters[mi].data.mutters
				if not lines.is_empty() and mi < _monster_views.size():
					_monster_views[mi].mutter(tr(lines[int(e.get("line", 0)) % lines.size()]))
					_sfx(&"whisper", e["position"], -4.0, monsters[mi].body.lane)
			&"jingle":
				_sfx(&"chime", e["position"], -12.0, sim.items[e["item"]].lane)
			&"ping":
				_show_ping(e)
			&"high_five":
				# Stamina is simulated by whoever moves the mover: refill on every machine.
				for k: String in ["a", "b"]:
					var hm3: MoverState = sim.movers[int(e[k])]
					hm3.stamina = 1.0
					_say(hm3.id, tr("Дай пять!"), 1.2)
				_playtest["high_fives"] = int(_playtest.get("high_fives", 0)) + 1
				_sfx(&"grab", e["position"], 0.0, e["lane"])
				Fx3D.popup(_actors, View3D.world(e["position"], e["lane"]) + Vector3(0, 1.2, 0), tr("✋ +сила"), Hud.COL_OK)
			&"thunder":
				if net == null or net.is_host:
					for tm: MonsterSim in monsters:
						tm.deaf = night.thunder_mask if night != null else 2.5
				Sfx.play(self, &"thunder", View3D.world(e["position"], 0), 0.0)
				if SettingsManager.camera_flashes:
					_flash = maxf(_flash, 0.55)
				director.shake(0.25)
				_hud.toast(tr("Гром! Пара секунд — шуми смело"), Hud.COL_LAMP)
			&"stomp":
				_sfx(&"stomp", e["position"], -6.0, _monster_lane(e))
			&"dash":
				_sfx(&"dash", e["position"], -3.0, _monster_lane(e))
			&"left":
				EventBus.monster_left.emit(e["position"])
				_sfx(&"leave", e["position"], -6.0, _monster_lane(e))
				_hud.toast(tr("Стало тихо. Оно ушло."), Hud.COL_OK)
			&"caught":
				var cm: MoverState = sim.movers[e["mover"]]
				if local_players.has(cm):
					var catcher: MonsterSim = _nearest_awake(cm.pos)
					if catcher != null:
						director.cut_to(View3D.world(catcher.body.pos, catcher.body.lane), GameManager.balance.catch_closeup_seconds)
					if SettingsManager.camera_flashes:
						_flash = 1.0
				EventBus.mover_caught.emit(e["mover"], e["position"])
				if local_players.has(cm):
					_caught_by.append(String(monsters[clampi(e.get("monster", 0), 0, monsters.size() - 1)].data.id))
				_mark_highlight(Replay.interest(&"caught"), e["mover"], tr("попался"), e["position"], cm.lane)
				_sfx(&"catch", e["position"], Sfx.volume_for_noise(10.0), cm.lane)
				EventBus.money_changed.emit(sim.money)
				if e["fine"] > 0:
					Fx3D.popup(_actors, View3D.world(e["position"], cm.lane), "-$%d" % e["fine"], Hud.COL_DANGER)


## An expensive fall: offline a short slow-mo (nobody else's clock to keep),
## online a zoom punch; both with a flash, if the player allows flashes.
func _moment(at: Vector3) -> void:
	director.punch(at)
	if not SettingsManager.camera_flashes:
		return
	_flash = maxf(_flash, 0.35)
	if net == null and replay_clip.is_empty() and Engine.time_scale == 1.0:
		Engine.time_scale = 0.3
		get_tree().create_timer(0.25, true, false, true).timeout.connect(func() -> void: Engine.time_scale = 1.0)


## Bits flying off a hit item (ItemData.debris), also kept for the replay.
func _debris(index: int, amount: float) -> void:
	var it: ItemState = sim.items[index]
	var at: Vector3 = View3D.world(it.center, it.lane)
	var floor_y: float = View3D.world(it.base, it.lane).y
	Fx3D.debris(_actors, at, it.data.debris, it.data.debris_color, amount, floor_y)
	if replay_clip.is_empty():
		recorder.add_fx(StringName("debris:%d" % index), it.center, amount, it.lane)


## A sound: to the noise scale (EventBus -> NoiseManager), to the monsters that
## hunt sounds (host), and a ring when it is loud enough to give you away.
func _noise(e: Dictionary) -> void:
	var amount: float = e["amount"]
	var at: Vector2 = e["position"]
	var kind: StringName = e.get("kind", &"impact")
	var lane: int = e.get("lane", 0)
	# Out of the house (the yard, the van) a sound does not count on the noise
	# meter: only what happens inside wakes the house (monsters still hear it).
	if _inside(at):
		EventBus.noise_emitted.emit(amount, at, e["loud"], kind)
	if net == null or net.is_host:
		for ms: MonsterSim in monsters:
			ms.hear(amount * ms.data.hearing(kind), at, lane, int(e.get("mover", -1)))
	if e["loud"] and player != null and director != null:
		var near: float = clampf(1.0 - at.distance_to(player.pos) / 900.0, 0.3, 1.0)
		director.shake(amount * GameManager.balance.shake_per_noise * near)
	if e["loud"] and amount >= GameManager.balance.ring_min_noise:
		Fx3D.ring(_actors, View3D.world(at, lane), amount)
		recorder.add_fx(&"ring", at, amount, lane)


## Host: two awake monsters on the same floor never stand in each other; the
## one behind is nudged back along the row (they pile up at a noise).
func _separate_monsters() -> void:
	for i: int in monsters.size():
		var a: MonsterSim = monsters[i]
		if not a.active or a.mood == MonsterSim.Mood.LURK:
			continue
		for j: int in range(i + 1, monsters.size()):
			var b: MonsterSim = monsters[j]
			if not b.active or b.mood == MonsterSim.Mood.LURK or a.body.lane != b.body.lane \
					or a.body.on_stairs != b.body.on_stairs or absf(a.body.pos.y - b.body.pos.y) > 30.0:
				continue
			var dx: float = b.body.pos.x - a.body.pos.x
			var gap: float = 46.0
			if absf(dx) >= gap:
				continue
			var s: float = 1.0 if dx >= 0.0 else -1.0
			var push: float = (gap - absf(dx)) * 0.5
			for pair: Array in [[a, -s], [b, s]]:
				var ms: MonsterSim = pair[0]
				var nx: float = ms.body.pos.x + float(pair[1]) * push
				ms.body.pos.x = sim.surfaces.clamp_x(ms.body.pos.x, nx, ms.body.pos.y, GameManager.balance.body_margin, ms.body.lane)


## Inside the house's walls (x between its outer walls).
func _inside(at: Vector2) -> bool:
	return at.x > layout.house_x0() - 4.0 and at.x < layout.house_x1() + 4.0


func _monster_lane(e: Dictionary) -> int:
	return monsters[clampi(e.get("monster", 0), 0, monsters.size() - 1)].body.lane


## Lane of the item or mover nearest to a point (for sounds without one).
func _lane_near(at: Vector2) -> int:
	var best: int = 0
	var best_d: float = INF
	for it: ItemState in sim.items:
		var d: float = it.center.distance_squared_to(at)
		if d < best_d:
			best_d = d
			best = it.lane
	return best


## Client side: the host ended the shift.
func finish_from_host(won: bool, awards: Array = [], left_early: bool = false) -> void:
	if not over:
		_host_awards.assign(awards)
		_finish(won, left_early)


func _can_depart(m: MoverState) -> bool:
	return sim.money > 0 and m.present and m.item == null and m.stun <= 0.0 \
			and m.grounded and not m.on_stairs and m.lane == 0 \
			and absf(m.pos.x - layout.van_x()) <= GameManager.balance.departure_radius \
			and absf(m.pos.y - layout.floor_y[0]) < GameManager.balance.departure_height_tolerance


## A deliberate hold at the van is a vote. The host validates every mover's
## position and cargo before banking the shift; Bob is not a voter.
func _step_departure(delta: float) -> bool:
	if director.intro_active():
		return false
	if sim.money <= 0:
		_hud.set_status(_idle_status())
		return false
	var nearby: bool = false
	var progress: float = 0.0
	for i: int in local_players.size():
		var m: MoverState = local_players[i]
		if not _can_depart(m):
			_departure_hold.erase(m.id)
			_departure_sent.erase(m.id)
			continue
		nearby = true
		if Input.is_action_pressed(StringName(_prefixes[i] + "depart")):
			var hold: float = minf(GameManager.balance.departure_hold_seconds, float(_departure_hold.get(m.id, 0.0)) + delta)
			_departure_hold[m.id] = hold
			if hold >= GameManager.balance.departure_hold_seconds and not _departure_ready.has(m.id) \
					and _elapsed - float(_departure_sent.get(m.id, -100.0)) >= 1.0:
				_departure_sent[m.id] = _elapsed
				if net != null and not net.is_host:
					net.request_depart_vote()
				else:
					request_depart_vote(m.id)
		elif not _departure_ready.has(m.id):
			_departure_hold.erase(m.id)
		progress = maxf(progress, float(_departure_hold.get(m.id, 0.0)))
	if nearby:
		var remaining: int = 0
		for it: ItemState in sim.items:
			if not it.delivered:
				remaining += it.data.delivered_value(it.integrity)
		var pct: int = roundi(100.0 * progress / GameManager.balance.departure_hold_seconds)
		var ready: int = _departure_ready.size()
		var needed: int = _departure_voters()
		_hud.set_status(tr("Фургон $%d · ещё до $%d · %ds · G/L/RB %d%% · готовы %d/%d") % [sim.money, remaining, ceili(time_left), pct, ready, needed])
	else:
		_hud.set_status(_idle_status())
	if net != null and not net.is_host:
		return false
	for m: MoverState in sim.movers:
		if _departure_ready.has(m.id) and not _can_depart(m):
			_departure_ready.erase(m.id)
	if _departure_voters() > 0 and _departure_ready.size() >= _departure_voters() and time_left > 0.0:
		_finish(false, true)
		return true
	return false


func _departure_voters() -> int:
	var seats: int = net.seats.size() if net != null else local_players.size()
	var count: int = 0
	for i: int in mini(seats, sim.movers.size()):
		if sim.movers[i].present:
			count += 1
	return count


## Also called by NetShift with the sender's seat, never a client-supplied id.
func request_depart_vote(mover_id: int) -> void:
	if net != null and not net.is_host:
		return
	if mover_id < 0 or mover_id >= sim.movers.size():
		return
	if _can_depart(sim.movers[mover_id]):
		_departure_ready[mover_id] = true


func _finish(won: bool, left_early: bool = false) -> void:
	over = true
	if net != null:
		net.send_end(won, left_early)
	var r := ShiftResult.new()
	r.house_id = house.id
	r.won = won
	r.left_early = left_early
	r.money = sim.money
	r.max_money = house.max_money()
	r.delivered_count = sim.delivered_count()
	r.total_count = sim.cargo_count()
	r.time = house.shift_duration - time_left
	r.playtest = _playtest.duplicate(true)
	r.playtest["mode"] = GameManager.mode
	r.playtest["crew"] = sim.movers.size()
	r.playtest["left_early"] = left_early
	for ms: MonsterSim in monsters:
		r.stuns += ms.catches
		r.wakes += ms.wakes
	r.stumbles = bob.stumbles if bob != null else 0
	for it: ItemState in sim.items:
		if it.decoy:
			continue
		r.items.append({
			"id": it.data.id, "name": it.data.display_name, "delivered": it.delivered,
			"integrity": it.integrity, "value": it.data.delivered_value(it.integrity) if it.delivered else 0,
		})
	r.stars = ShiftResult.compute_stars(r.money, r.max_money, GameManager.balance.star_thresholds)
	_journal(r, won, left_early)
	r.peak_noise = _peak_noise
	# The same review on every machine: the seed comes from the shared result.
	r.review = Reviews.pick(GameManager.catalog.reviews, r, r.money * 31 + r.delivered_count * 7 + r.stuns)
	var order: OrderData = GameManager.selected_order
	if order != null:
		r.order_text = order.text
		r.order_done = Orders.done(order, r)
		r.order_bonus = roundi(order.bonus * GameManager.order_mul) if r.order_done else 0
	if net == null or net.is_host:
		r.awards = Awards.compute(sim.movers, seat_names())
	else:
		r.awards = _host_awards
	# A planned escape should replay the decision at the van, not an unrelated
	# earlier mishap that happened to score higher as a highlight.
	GameManager.last_replay = _replay_clip_now() if left_early or _highlight.is_empty() else _highlight
	GameManager.last_replay["outcome"] = "early" if left_early else ("clear" if won else "dawn")
	GameManager.last_replay["money"] = r.money
	EventBus.shift_ended.emit(r)
	_hud.toast(tr("Уехали с добычей") if left_early else (tr("Всё в фургоне") if won else tr("Рассвет застал вас")), Hud.COL_LAMP)
	# The dawn outro, then the results screen.
	_start_outro(won, r)
	get_tree().create_timer(GameManager.balance.outro_seconds).timeout.connect(GameManager.show_results)


## Dawn: the camera pulls back to the yard, whatever was delivered is roped
## onto the van and it drives off (empty, with a sad horn, if nothing was).
func _start_outro(won: bool, r: ShiftResult = null) -> void:
	director.start_outro(GameManager.balance.outro_seconds)
	_hud.hide_title()
	if r != null:
		_take_photo(r)
	if diorama.van == null:
		return
	var top: float = Diorama.model_box(diorama.van).end.y
	var stack: float = 0.0
	for it: ItemState in sim.items:
		if not it.delivered or it.decoy:
			continue
		var ride := ItemState.new()
		ride.data = it.data
		ride.integrity = it.integrity
		var view := Item3D.new()
		_actors.add_child(view)
		view.setup(ride)
		view.set_process(false)
		view.position = diorama.van.position + Vector3(0.0, top - diorama.van.position.y + stack + View3D.m(it.data.height) * 0.5, 0.0)
		view.rotation.z = randf_range(-0.12, 0.12)
		stack += View3D.m(it.data.height) * 0.8
		_cargo.append(view)
	if _cargo.is_empty():
		Sfx.play(self, &"sad", diorama.van.position, -4.0)
	elif won:
		Sfx.play(self, &"deliver", diorama.van.position, -2.0)


## The crew photo for the results (CrewPhoto renders it offscreen).
func _take_photo(r: ShiftResult) -> void:
	GameManager.last_photo = null
	var photo := CrewPhoto.new()
	var names: PackedStringArray = seat_names()
	var views: Array[Character3D] = _views.duplicate()
	if _bob_view != null:
		views.append(_bob_view)
	for v: Character3D in views:
		if v.mover == null or not v.mover.present:
			continue
		photo.crew.append({"color": v.color, "outfit": v.outfit_ids, "bob": v == _bob_view,
			"name": names[v.mover.id] if v.mover.id < names.size() else v.display_name})
	for it: ItemState in sim.items:
		if it.delivered and not it.decoy:
			photo.items.append({"data": it.data, "integrity": it.integrity})
	photo.house_name = tr(house.display_name)
	photo.accent = house.accent
	photo.money = r.money
	photo.stars = r.stars
	photo.week = SaveManager.data.week
	if not r.awards.is_empty():
		var a: Dictionary = r.awards[0]
		photo.award = "%s — %s" % [tr(a["title"]), a["name"]]
	photo.taken.connect(func(img: Image) -> void: GameManager.last_photo = img)
	add_child(photo)


## The van (and its cargo) drives off to the left once the camera is there.
func _drive_van(delta: float) -> void:
	if diorama.van == null or director.outro_progress() < 0.4:
		return
	var speed: float = 0.4 + _van_drive * 1.6
	var dx: float = speed * delta
	_van_drive += dx
	diorama.van.position.x -= dx
	for c: Node3D in _cargo:
		c.position.x -= dx


## The screen darkens at the edges in the colour of the nearest awake monster
## as it gets close to the local player; a heartbeat when it is very close.
func _danger_vignette() -> void:
	var b: GameBalance = GameManager.balance
	var near: MonsterSim = _nearest_awake(player.pos) if player != null else null
	var k: float = 0.0
	var col := Color(0.02, 0.02, 0.05)
	if near != null and near.body.lane == player.lane:
		var d: float = near.body.pos.distance_to(player.pos)
		k = clampf(1.0 - d / b.danger_distance, 0.0, 1.0)
		col = near.data.glow_color.darkened(0.6)
		if d < b.heartbeat_distance and Engine.get_process_frames() % 50 == 0:
			Sfx.play(self, &"heartbeat", View3D.world(player.pos, player.lane), -6.0)
	# The final rush: the edges pulse red until dawn.
	if rush == 2 and not over:
		var pulse: float = 0.3 + 0.12 * sin(Time.get_ticks_msec() / 1000.0 * 4.0)
		if pulse > k:
			k = pulse
			col = Color(0.45, 0.02, 0.04)
	diorama.screen_fx.set_shader_parameter(&"vignette", 0.25 + 0.6 * k)
	diorama.screen_fx.set_shader_parameter(&"vignette_color", col)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - get_process_delta_time() * 2.5)
		diorama.screen_fx.set_shader_parameter(&"flash", _flash)


## The HUD's pace and health lines for the players at this screen.
func _update_stats() -> void:
	var stats: Array[Dictionary] = []
	for i: int in local_players.size():
		var m: MoverState = local_players[i]
		stats.append({"name": (tr("Игрок %d") % (i + 1)) if local_players.size() > 1 else "", "pace": m.pace,
			"hp": m.hp / GameManager.balance.max_hp, "down": m.down})
	_hud.set_stats(stats)


func _refresh_hud() -> void:
	_update_stats()
	_hud.set_money(sim.money, house.max_money())
	_hud.set_time(time_left, house.shift_duration)
	if _van_clock != null:
		var s: int = ceili(maxf(0.0, time_left))
		_van_clock.text = "%d:%02d" % [floori(s / 60.0), s % 60]
	_hud.set_monster(awake_count() > 0, roundi(house.monster.wake_noise - wake_drop))
	var colors: Array[Color] = []
	var done: Array[bool] = []
	for it: ItemState in sim.items:
		if it.decoy:
			continue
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


## One floating hint per local player: "E" over the nearest free grip, the
## tool on the van hook in front of them, or the doorway key.
func _build_hints() -> void:
	for m: MoverState in local_players:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.pixel_size = 0.0026
		l.font_size = 30
		l.outline_size = 10
		l.outline_modulate = Color(0.02, 0.03, 0.07, 0.9)
		l.modulate = PLAYER_COLORS[m.id % PLAYER_COLORS.size()]
		l.no_depth_test = true
		l.render_priority = 4
		_actors.add_child(l)
		_hints.append(l)
	_van_label = Label3D.new()
	_van_label.text = tr("← В ФУРГОН")
	_van_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_van_label.pixel_size = 0.004
	_van_label.font_size = 40
	_van_label.modulate = Hud.COL_LAMP
	_van_label.outline_size = 10
	_van_label.no_depth_test = true
	_van_label.position = View3D.world(Vector2(layout.house_x0() - 60.0, layout.floor_y[0] - 250.0), 0)
	_van_label.visible = false
	_actors.add_child(_van_label)
	_van_clock = Label3D.new()
	_van_clock.pixel_size = 0.0024
	_van_clock.font_size = 36
	_van_clock.modulate = Color(1.0, 0.25, 0.18)
	_van_clock.outline_size = 12
	_van_clock.outline_modulate = Color(0.05, 0.01, 0.01, 0.95)
	_van_clock.position = View3D.world(Vector2(layout.van_x(), layout.floor_y[0] - 90.0), 0) + Vector3(0, 0, 0.55)
	if diorama.van != null:
		# On the van's side, wherever it stands (behind the yard path).
		_van_clock.position.z = diorama.van.position.z + 0.55
	_actors.add_child(_van_clock)


func _update_hints() -> void:
	for i: int in _hints.size():
		var m: MoverState = local_players[i]
		var l: Label3D = _hints[i]
		l.text = ""
		if over or not replay_clip.is_empty() or not m.present:
			continue
		if m.down:
			l.text = tr("Без сознания… ждём, пока донесут до фургона")
			l.position = View3D.world(m.pos, m.lane) + Vector3(0, 1.45 if m.dragged_by >= 0 else 0.7, 0.2)
			continue
		if m.dragging >= 0:
			l.text = tr("Неси в рамку у фургона · E — опустить")
			l.position = View3D.world(m.pos, m.lane) + Vector3(0, 1.3, 0.2)
			continue
		var body: int = sim.downed_near(m)
		if body >= 0 and m.item == null:
			l.text = tr("E — взвалить на спину")
			l.position = View3D.world(sim.movers[body].pos, m.lane) + Vector3(0, 0.8, 0.2)
			continue
		if m.hidden:
			var left: int = ceili(GameManager.balance.hide_max_seconds - m.hide_time)
			l.text = tr("В укрытии: тихо! E — выйти") + (" · %d" % left if left <= 8 else "")
			var sus: float = 0.0
			for ms: MonsterSim in monsters:
				if ms.active and ms.suspect == m.hide:
					sus = maxf(sus, ms.suspicion / maxf(0.01, ms.data.suspicion_found))
			if sus > 0.0:
				l.text += "\n" + tr("Подозрение: %d%%") % mini(100, roundi(100.0 * sus))
			l.position = View3D.world(m.pos, m.lane) + Vector3(0, 1.3, 0.2)
			continue
		var spot: int = sim.hide_near(m)
		if spot >= 0 and sim.nearest_free_grip(m, GameManager.balance.grab_radius).x < 0:
			l.text = tr("E — спрятаться") if m.item == null else tr("Сначала положи груз (E)")
			l.position = View3D.world(Vector2(float(sim.hides[spot]["x"]), m.pos.y), m.lane) + Vector3(0, 1.3, 0.2)
			continue
		if m.item != null:
			# Carrying at a throw window: out it goes (or down on the rope).
			if not is_nan(sim.surfaces.window_near(m.pos, m.lane, GameManager.balance.window_radius)):
				var roped: bool = m.tool != null and m.tool.rope
				l.text = tr("E — спустить на верёвке") if roped else tr("E — в окно!")
				l.position = View3D.world(m.pos, m.lane) + Vector3(0, 1.1, 0)
			continue
		if _can_depart(m):
			# Shared-screen players use the single HUD vote line. Two 3D prompts
			# over the van overlap when the crew gathers there.
			if local_players.size() > 1:
				continue
			l.text = (tr("L / RB — уехать (удерживать)") if _prefixes[i] == "p2_" else tr("G / RB — уехать (удерживать)")) + "\n" + tr("T → «Сюда!» — гудок-приманка")
			l.position = View3D.world(m.pos, m.lane) + Vector3(0, 1.16,
				diorama.walk_z(m.pos, m.lane, m.depth) - View3D.lane_z(m.lane))
			continue
		if m.item == null and m.lane == sim.delivery_lane and sim.delivery_zone.has_point(m.pos + Vector2(0.0, -20.0)) and _someone_carries():
			l.text = tr("Грузчик: доставка +%d%%") % roundi(100.0 * GameManager.balance.loader_bonus)
			l.position = View3D.world(m.pos, m.lane) + Vector3(0, 1.2, 0.2)
			continue
		var fixing: HouseEvent = _fixable_event(m)
		if fixing != null:
			l.text = tr(fixing.data.fix_hint) % roundi(100.0 * fixing.progress)
			l.position = View3D.world(fixing.spot, m.lane) + Vector3(0, 1.0, 0.2)
			continue
		var found: Vector2i = sim.nearest_free_grip(m, GameManager.balance.grip_hint_radius)
		if found.x >= 0:
			var it: ItemState = sim.items[found.x]
			var reach: bool = sim.nearest_free_grip(m, GameManager.balance.grab_radius).x >= 0
			l.text = "E" if reach else "·E·"
			if it.attached > 0.0:
				# Fixed in place: grab starts unhooking; the hint shows how far along.
				l.text = (tr("Снимаем… %d%%") % roundi(100.0 * (1.0 - it.attached / it.data.unhook_time))) if it.unhooker == m.id else (tr("E — снять") if reach else "·E·")
			# Its handling rule, taught right at the object before anyone lifts it.
			if not it.data.rule_text.is_empty():
				l.text += "\n" + tr(it.data.rule_text)
			l.position = View3D.world(sim.grip_pos(it, found.y), it.lane) + Vector3(0, 0.25 + Item3D.HOLD_LIFT, 0.2)
			continue
		var hook: int = sim.rack.hook_near(m.pos, GameManager.balance.rack_reach, m.id) if sim.rack != null else -1
		if hook >= 0:
			var t: ToolData = sim.rack.tools[hook]
			if sim.rack.holders[hook] == m.id:
				l.text = tr("E — повесить: %s") % tr(t.display_name)
			elif sim.rack.count_of(m.id) >= sim.rack.max_per_mover:
				l.text = tr("Руки заняты: не больше %d") % sim.rack.max_per_mover
			else:
				l.text = tr("E — взять: %s") % tr(t.display_name)
			l.position = View3D.world(sim.rack.spots[hook], 0) + Vector3(0, 0.95, 0.2)
			continue
		# A mate close by and a tool in hand: Z hands it over.
		var gto: int = sim.give_target(m)
		if gto >= 0 and m.item == null:
			var last: ToolData = sim.rack.tools_of(m.id).back()
			l.text = tr("Z — передать: %s") % tr(last.display_name)
			l.position = View3D.world(sim.movers[gto].pos, m.lane) + Vector3(0, 1.3, 0.2)
			continue


func _exit_tree() -> void:
	VoiceService.listen(false)
	Engine.time_scale = 1.0
	NoiseManager.end_shift()
	for peer: int in _voices:
		VoiceService.unregister_speaker(peer)


func _on_house_creaked(at: Vector2) -> void:
	_sfx(&"creak", at, Sfx.volume_for_noise(house.creak_noise(house.shift_duration - time_left)))
	# The house answers: somewhere a door slams (view and sound only; the creak
	# already made its noise).
	var door: Vector3 = diorama.slam_door_near(at)
	if door != Vector3.INF:
		Sfx.play(self, &"door_slam", door, -4.0)
	if house.shift_duration - time_left > house.first_creak_time:
		_hud.toast(tr("Где-то в доме скрипнуло…"), Hud.COL_LAMP)


func _on_menu() -> void:
	get_tree().paused = false
	if net != null or GameManager.mode == GameManager.Mode.ONLINE:
		GameManager.leave_online()
	else:
		GameManager.go_to_menu()


## The lair's treasure (HouseData.treasure): on every machine, same place, so
## item lists match for snapshots and clips.
func _add_treasure() -> void:
	var lair: int = layout.lair_room()
	if house.treasure == null or lair < 0:
		return
	var at: Vector2 = layout.room_centers()[lair] + Vector2(-50.0, 0.0)
	var state: ItemState = sim.add_item(house.treasure, at)
	state.lane = layout.rooms[lair].lane
	state.home_lane = state.lane
	var view := Item3D.new()
	view.name = "Treasure"
	view.diorama = diorama
	_actors.add_child(view)
	view.setup(state)
	_item_views.append(view)


## A rarity for the trophy shelf (GameManager.rarity, the host's pick), in a
## room picked by its id and the house (the same on every machine).
func _add_rarity() -> void:
	var r: ItemData = GameManager.rarity if replay_clip.is_empty() else GameManager.catalog.rarity_by_id(StringName(str(replay_clip.get("rarity", ""))))
	var centers: PackedVector2Array = layout.room_centers()
	if r == null or centers.is_empty():
		return
	var k: int = absi(hash(String(r.id) + String(house.id))) % centers.size()
	if k == layout.lair_room() and centers.size() > 1:
		k = (k + 1) % centers.size()
	var state: ItemState = sim.add_item(r, centers[k] + Vector2(40.0, 0.0))
	state.lane = layout.rooms[k].lane
	state.home_lane = state.lane
	var view := Item3D.new()
	view.name = "Rarity"
	view.diorama = diorama
	_actors.add_child(view)
	view.setup(state)
	_item_views.append(view)
	_start_toast(tr("В доме есть редкость для полки: %s") % tr(r.display_name), Hud.COL_LAMP)


## False loot: a hidden, too-good copy of the house's priciest item, added on
## every machine (same item list for snapshots and clips) when the house has a
## &"lure" event. It stays "delivered" (hidden) until FalseLoot puts it out.
func _add_decoy() -> int:
	var wanted: bool = false
	for ev: HouseEventData in house.events:
		wanted = wanted or (ev != null and ev.kind == &"lure")
	if not wanted:
		return -1
	var best: ItemData = null
	for d: ItemData in house.items:
		if not d.bonus and not d.cushion and d.flee_speed <= 0.0 and (best == null or d.price > best.price):
			best = d
	if best == null:
		return -1
	var fake: ItemData = best.duplicate()
	fake.bonus = true
	fake.unhook_time = 0.0
	fake.chime_noise = 0.0
	fake.tilt_noise_per_sec = 0.0
	var state: ItemState = sim.add_item(fake, layout.attic_point())
	state.decoy = true
	state.delivered = true
	var view := Item3D.new()
	view.name = "Decoy"
	view.diorama = diorama
	_actors.add_child(view)
	view.setup(state)
	_item_views.append(view)
	return state.id


## The hiding spots in the diorama (wardrobes, bushes).
func _build_hides() -> void:
	for i: int in sim.hides.size():
		var v := HideSpot3D.new()
		v.name = "Hide%d" % i
		_actors.add_child(v)
		v.setup(sim.hides[i], i, sim, diorama)
		v.color_of = _mover_color


## A mover's colour (players by seat, Bob green).
func _mover_color(id: int) -> Color:
	if id >= 0 and id < _views.size():
		return _views[id].color
	return _bob_view.color if _bob_view != null else Color.WHITE


## The shift's house events (the deck), the fuse box and a sign per event.
func _build_events() -> void:
	if house.events.is_empty():
		return
	house_events = HouseEvents.new()
	house_events.gap_seconds = GameManager.balance.house_event_gap
	# Seeded by house, week and shift: the same save plays the same deck.
	house_events.setup(house, hash(String(house.id)) + SaveManager.data.week * 97 + SaveManager.data.shift_in_week * 13, _decoy_id)
	power = house_events.power()
	if power != null:
		_fuse_view = FuseBox3D.new()
		_fuse_view.name = "FuseBox"
		_actors.add_child(_fuse_view)
		_fuse_view.setup(power)
	for r: HouseEvent in house_events.runners:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.pixel_size = 0.0032
		l.font_size = 40
		l.outline_size = 12
		l.outline_modulate = Color(0.05, 0.02, 0.02, 0.95)
		l.modulate = Hud.COL_DANGER
		l.no_depth_test = true
		l.render_priority = 4
		l.visible = false
		_actors.add_child(l)
		_event_marks.append(l)


## Host/solo: the deck. Local movers hold E through their own input; remote
## ones through their "fix" messages (every event checks can_fix itself).
func _step_events(delta: float) -> void:
	if house_events == null or director.intro_active():
		return
	house_events.step(delta, house.shift_duration - time_left, time_left, NoiseManager.level, sim,
		func(m: MoverState) -> bool: return m.grab if m.simulated else bool(_remote_fix.get(m.id, false)))
	dispatch(house_events.events)
	if net != null:
		for e: Dictionary in house_events.events:
			net.forward_event(e)


## The event this mover could work right now (null = none).
func _fixable_event(m: MoverState) -> HouseEvent:
	if house_events == null:
		return null
	for r: HouseEvent in house_events.runners:
		if r.can_fix(m):
			return r
	return null


## Client: tell the host when our mover starts or stops holding E at a spot.
func _client_fix() -> void:
	var on: bool = _fixable_event(player) != null and player.grab
	if on != _fix_sent:
		_fix_sent = on
		net.request_fix(on)


## Host: a client's hold at an event spot (their own seat only).
func set_remote_fix(mover_id: int, on: bool) -> void:
	if mover_id >= 0 and mover_id < sim.movers.size():
		_remote_fix[mover_id] = on


## A house event changed phase: sound, toast, telemetry (on every machine).
func _on_house_event(e: Dictionary) -> void:
	var i: int = e["index"]
	if house_events == null or i < 0 or i >= house_events.runners.size():
		return
	var r: HouseEvent = house_events.runners[i]
	var d: HouseEventData = r.data
	var at: Vector2 = e["position"]
	var lane: int = e["lane"]
	var room: String = _room_name(at, lane)
	var t: float = snappedf(house.shift_duration - time_left, 0.1)
	match e["phase"]:
		&"warn":
			_sfx(d.warn_sound, at, -2.0, lane)
			_hud.toast(_fmt(tr(d.warn_text), room), Hud.COL_LAMP)
		&"start":
			(_playtest.get_or_add("events", []) as Array).append({"id": String(d.id), "t": t})
			_sfx(d.start_sound, at, 0.0, lane)
			_hud.toast(_fmt(tr(d.start_text), room), Hud.COL_DANGER)
		&"end":
			(_playtest.get_or_add("events_done", []) as Array).append({"id": String(d.id), "t": t, "fixed": e["mover"] >= 0})
			_sfx(d.end_sound, at, 0.0, lane)
			var names: PackedStringArray = seat_names()
			var who: int = e["mover"]
			_hud.toast(_fmt(tr(d.end_text), names[who]) if who >= 0 and who < names.size() else tr(d.end_text_self), Hud.COL_OK)


static func _fmt(text: String, arg: String) -> String:
	return text % arg if text.contains("%s") else text


## A room's name for toasts ("" -> "первый этаж" style fallback).
func _room_name(at: Vector2, lane: int) -> String:
	var i: int = layout.room_at(at, lane)
	if i < 0 and lane > 0:
		i = layout.room_at(at, lane - 1)
	return tr(layout.rooms[i].name) if i >= 0 and not layout.rooms[i].name.is_empty() else tr("первый этаж")


## Event signs and the jammed door leaves follow the event states (every machine).
func _update_event_view() -> void:
	if house_events == null:
		return
	var blink: float = 0.65 + 0.35 * sin(Time.get_ticks_msec() / 1000.0 * 5.0)
	for r: HouseEvent in house_events.runners:
		var l: Label3D = _event_marks[r.index]
		# Moving furniture: the sign rides on the item, which rattles.
		if r is FurnitureShove and r.target >= 0 and r.target < sim.items.size():
			var it: ItemState = sim.items[r.target]
			r.spot = it.base
			r.lane = it.lane
			if r.state == HouseEvent.State.WARNING or r.state == HouseEvent.State.ACTIVE:
				_item_views[r.target].rattle(0.12)
		# The fuse box has its own sign.
		l.visible = r.is_active() and not (r is PowerGrid) and not r.data.mark_text.is_empty() and not over and replay_clip.is_empty()
		if l.visible:
			l.text = tr(r.data.mark_text)
			l.modulate.a = blink
			if r is DoorJam:
				l.position = Vector3(View3D.m(r.spot.x), -View3D.m(r.spot.y) + 1.25, View3D.lane_back(r.lane) + 0.15)
			else:
				l.position = View3D.world(r.spot, r.lane) + Vector3(0, 1.1, 0)
		if r is StairRubble:
			_rubble_view(r)
		if r is DoorJam and r.target >= 0:
			diorama.jam_door(r.spot, r.lane, r.state == HouseEvent.State.ACTIVE, r.state == HouseEvent.State.WARNING)


## The status line when nobody is at the van: the controls, or the event on.
func _idle_status() -> String:
	if house_events != null:
		for r: HouseEvent in house_events.runners:
			if r.is_active() and not r.data.status_text.is_empty():
				return _fmt(tr(r.data.status_text), _room_name(r.spot, r.lane if not (r is DoorJam) else (r as DoorJam).back_lane))
	return _controls_status


## Gear rack right behind the van: the tools the company loaded, one hook each.
func _build_rack() -> void:
	var list: Array[ToolData] = []
	for id: String in GameManager.van_tool_ids:
		var t: ToolData = GameManager.catalog.tool_by_id(StringName(id))
		if t != null:
			list.append(t)
	if list.is_empty():
		return
	sim.rack = ToolRack.new()
	var from_x: float = sim.delivery_zone.end.x + RACK_GAP
	sim.rack.setup(list, from_x, from_x + RACK_SPACING * (list.size() + 1), sim.respawn_point.y,
		GameManager.balance.max_tools_per_mover)
	var view := Rack3D.new()
	view.name = "Rack"
	_actors.add_child(view)
	view.setup(sim.rack)


## Monsters for this crew (host/solo decide; clients and replays follow). Only
## the first one has sleeping eyes in the attic.
func _build_monsters(replaying: bool, players: int) -> void:
	var kinds: Array[MonsterData] = house.monsters_for(99)
	var count: int = house.monsters_for(players).size()
	if replaying:
		count = Replay.monster_count(replay_clip)
	elif net != null and not net.is_host:
		count = GameManager.shift_monsters
	count = clampi(count, 1, kinds.size())
	GameManager.shift_monsters = count
	var sleep_at: Vector3 = View3D.world(layout.attic_point(), layout.lanes() - 1)
	for i: int in count:
		var ms := MonsterSim.new(kinds[i], sim, nav, i)
		monsters.append(ms)
		if ms.data.disguise:
			# A mimic stands as furniture in a room picked by the house (not the hall).
			var centers: PackedVector2Array = layout.room_centers()
			var lanes: PackedInt32Array = layout.room_lanes()
			var k: int = 1 + absi(hash(house.id)) % maxi(1, centers.size() - 1)
			ms.disguise_at(centers[k] + Vector2(60.0, 0.0), lanes[k])
		var view := Monster3D.new()
		view.diorama = diorama
		view.name = "Monster%d" % i
		_actors.add_child(view)
		view.setup(ms, sleep_at if i == 0 else Vector3.INF)
		_monster_views.append(view)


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


## Every present mover (Bob too) is down.
func _crew_out() -> bool:
	var any: bool = false
	for m: MoverState in sim.movers:
		if m.present:
			any = true
			if not m.down:
				return false
	return any


var _slick_said: Dictionary[int, float] = {}

## Spare-mover jobs show at once: whoever lights the way for a carrier says so
## over their head (the carrier walks faster on the stairs, never stumbles).
func _helper_marks() -> void:
	if over or not replay_clip.is_empty():
		return
	for m: MoverState in sim.movers:
		if m.item == null:
			continue
		# Tiles under a load: say so once in a while.
		if sim.surfaces.slick_at(m.pos, m.lane) and _elapsed - float(_slick_said.get(m.id, -100.0)) > 12.0:
			_slick_said[m.id] = _elapsed
			_say(m.id, tr("Ой, скользко!"), 1.2)
		var o: int = sim.lit_by(m)
		if o >= 0:
			_say(o, tr("💡 Свечу!"), 0.3)


func _someone_carries() -> bool:
	for m: MoverState in sim.movers:
		if m.item != null:
			return true
	return false


## Host/solo: the last seconds before dawn wake the whole house. A warning
## first (the sky reddens, a rumble), then every sleeping monster wakes and
## all of them rage. Events go to clients like any other.
func _final_rush() -> void:
	if director.intro_active() or over or house.shift_duration <= 0.0:
		return
	var ev: Array[Dictionary] = rush_step()
	if ev.is_empty():
		return
	dispatch(ev)
	if net != null:
		for e: Dictionary in ev:
			net.forward_event(e)


## The rush decision on the clock (host): returns the events to show.
func rush_step() -> Array[Dictionary]:
	var b: GameBalance = GameManager.balance
	var ev: Array[Dictionary] = []
	if rush == 0 and time_left <= b.final_rush_seconds + b.final_rush_warning:
		rush = 1
		ev.append({"type": &"rush", "phase": &"warn", "position": layout.attic_point()})
	elif rush == 1 and time_left <= b.final_rush_seconds:
		rush = 2
		for ms: MonsterSim in monsters:
			if not ms.active:
				ms.wake(layout.room_centers(), layout.room_lanes())
				ev.append_array(ms.events)
				ms.events.clear()
			ms.rage = maxf(ms.rage, _base_rage + b.rage_per_wake * _wakes_total) * b.final_rush_rage
		# Last, so its big toast stays on top of the wake ones.
		ev.append({"type": &"rush", "phase": &"on", "position": layout.attic_point()})
	return ev


## Host/solo: later weeks of the company are harder: the house starts jumpier
## (a lower wake threshold, shown as "порог" in the HUD) and monsters faster.
func _week_difficulty() -> void:
	if net != null and not net.is_host:
		return
	var b: GameBalance = GameManager.balance
	var weeks: int = maxi(0, SaveManager.data.week - 1)
	wake_drop = minf(b.week_wake_drop_max, b.week_wake_drop * weeks)
	_base_rage = (1.0 + b.week_rage * weeks) * (night.rage_mul if night != null else 1.0)
	if weeks > 0 and replay_clip.is_empty():
		_week_line = tr("Неделя %d: дома чутче (порог %d), монстры злее") % [weeks + 1, roundi(house.monster.wake_noise - wake_drop)]
	for ms: MonsterSim in monsters:
		ms.rage = _base_rage


## Two figures on the same spot: the later one steps a little towards the
## camera in the view (the sim is untouched), so they never melt into one.
func _separate_views() -> void:
	var all: Array[Character3D] = _views.duplicate()
	if _bob_view != null:
		all.append(_bob_view)
	for v: Character3D in all:
		v.nudge_z = move_toward(v.nudge_z, 0.0, get_process_delta_time() * 0.6)
	for i: int in all.size():
		var a: MoverState = all[i].mover
		if a == null or not a.present:
			continue
		for j: int in range(i + 1, all.size()):
			var b: MoverState = all[j].mover
			if b == null or not b.present or b.lane != a.lane:
				continue
			if absf(a.pos.x - b.pos.x) < 26.0 and absf(a.pos.y - b.pos.y) < 20.0 and absf(a.depth - b.depth) < 0.2:
				all[j].nudge_z = minf(0.22, all[j].nudge_z + get_process_delta_time() * 1.5)


## The shift's opening lines wait for the intro to end (they would cover the
## title card).
var _pending_toasts: Array[Array] = []
## True while _ready runs (before the intro starts).
var _opening: bool = true

func _start_toast(text: String, color: Color = Hud.COL_INK) -> void:
	# (During _ready the intro has not started yet: skip_intro says if it will.)
	if (director != null and director.intro_active()) or (_opening and not GameManager.skip_intro and replay_clip.is_empty()):
		_pending_toasts.append([text, color])
	else:
		_hud.toast(text, color)


func _flush_start_toasts() -> void:
	if _pending_toasts.is_empty() or director.intro_active():
		return
	for t: Array in _pending_toasts:
		_hud.toast(t[0], t[1])
	_pending_toasts.clear()


# --- pings (player interaction) ---------------------------------------------

## Pings: Z / d-pad up marks a spot for the whole crew, by context: a monster
## close by = "Опасно!", an item close by = "Берём!", else "Сюда!" where you
## stand. Seen by everyone (forwarded by the host), in the pinger's colour.
const PING_LIFE: float = 4.0
var _ping_ready: float = 0.0

## Dev hook (tools/screenshot.gd call=debug_knock:0@t): knocks a mover out.
func debug_knock(i: int) -> void:
	if i >= 0 and i < sim.movers.size():
		sim.hurt(sim.movers[i], 9999.0)


func _try_ping() -> void:
	if player == null or over or not replay_clip.is_empty() or director.intro_active():
		return
	if not Input.is_action_just_pressed(&"ping") or _elapsed < _ping_ready:
		return
	_ping_ready = _elapsed + 0.6
	var m: MoverState = player
	# Next to a mate with a tool in hand: Z hands it over instead.
	var mate: int = sim.give_target(m)
	if mate >= 0:
		if net != null and not net.is_host:
			net.request_give(mate)
		else:
			remote_give(m.id, mate)
		return
	var e: Dictionary = {"type": &"ping", "kind": &"here", "position": m.pos, "lane": m.lane, "mover": m.id, "item": -1}
	var danger: MonsterSim = null
	for ms: MonsterSim in monsters:
		if ms.active and ms.mood != MonsterSim.Mood.LURK and ms.body.lane == m.lane and ms.body.pos.distance_to(m.pos) < 450.0:
			danger = ms
	var found: Vector2i = sim.nearest_free_grip(m, 220.0)
	if danger != null:
		e["kind"] = &"danger"
		e["position"] = danger.body.pos
	elif found.x >= 0:
		e["kind"] = &"item"
		e["item"] = found.x
		e["position"] = sim.items[found.x].center
		e["lane"] = sim.items[found.x].lane
		_item_pings += 1
	if net != null and not net.is_host:
		net.request_ping(e)
		return
	dispatch([e])
	if net != null:
		net.forward_event(e)


## Host: `from` hands its last tool to `to` (Z next to them; a client asks
## through NetShift "give").
func remote_give(from: int, to: int) -> void:
	if from < 0 or to < 0 or from >= sim.movers.size() or to >= sim.movers.size():
		return
	if sim.give_tool(sim.movers[from], sim.movers[to]):
		var e: Dictionary = sim.events.pop_back()
		dispatch([e])
		if net != null:
			net.forward_event(e)


## Host: a client's ping (their own seat only).
func remote_ping(mover_id: int, data: Dictionary) -> void:
	var e: Dictionary = {"type": &"ping", "kind": StringName(data.get("kind", "here")), "position": data.get("position", Vector2.ZERO),
		"lane": int(data.get("lane", 0)), "mover": mover_id, "item": int(data.get("item", -1))}
	dispatch([e])
	if net != null:
		net.forward_event(e)


func _show_ping(e: Dictionary) -> void:
	var texts: Dictionary = {&"here": "⬇ Сюда!", &"danger": "⚠ Опасно!", &"item": "★ Берём!"}
	var kind: StringName = e.get("kind", &"here")
	var l := Label3D.new()
	l.text = tr(texts.get(kind, "⬇ Сюда!"))
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.0034
	l.font_size = 40
	l.outline_size = 12
	l.outline_modulate = Color(0.02, 0.02, 0.05, 0.95)
	l.modulate = Hud.COL_DANGER if kind == &"danger" else _mover_color(int(e.get("mover", 0)))
	l.no_depth_test = true
	l.render_priority = 5
	var at: Vector2 = e["position"]
	l.position = View3D.world(at, int(e.get("lane", 0))) + Vector3(0, 1.0 if kind != &"here" else 1.25, 0.2)
	_actors.add_child(l)
	var tw: Tween = l.create_tween()
	tw.tween_property(l, ^"position:y", l.position.y + 0.15, 0.25).set_trans(Tween.TRANS_BACK)
	tw.tween_interval(PING_LIFE - 1.0)
	tw.tween_property(l, ^"modulate:a", 0.0, 0.75)
	tw.tween_callback(l.queue_free)
	Sfx.play(self, &"ping", View3D.world(at, int(e.get("lane", 0))), -6.0)
	# Bob comes over when the player pings "here" (or an item).
	if bob != null and kind != &"danger" and int(e.get("mover", -1)) == player.id:
		bob.summon()


func _has_mate_near(m: MoverState) -> bool:
	for o: MoverState in sim.movers:
		if o != m and o.present and not o.down and not o.hidden and o.lane == m.lane \
				and o.pos.distance_to(m.pos) <= GameManager.balance.together_radius:
			return true
	return false


## Host/solo: two movers waving at each other close by give a high five
## (stamina refilled on every machine, see dispatch "high_five").
const WAVE_EMOTE: int = 2
var _five_ready: Dictionary[String, float] = {}

func _high_fives() -> void:
	var b: GameBalance = GameManager.balance
	for i: int in sim.movers.size():
		var a: MoverState = sim.movers[i]
		if a.emote != WAVE_EMOTE or not a.present or a.down:
			continue
		for j: int in range(i + 1, sim.movers.size()):
			var c: MoverState = sim.movers[j]
			if c.emote != WAVE_EMOTE or not c.present or c.down or c.lane != a.lane or c.pos.distance_to(a.pos) > b.high_five_radius:
				continue
			var key: String = "%d-%d" % [i, j]
			if _elapsed < float(_five_ready.get(key, -1.0)):
				continue
			_five_ready[key] = _elapsed + b.high_five_cooldown
			var e: Dictionary = {"type": &"high_five", "a": i, "b": j, "position": (a.pos + c.pos) * 0.5, "lane": a.lane}
			dispatch([e])
			if net != null:
				net.forward_event(e)


## The heap on a flight (StairRubble): a toppled wardrobe and boards, shown
## while the flight is closed.
var _rubble_views: Dictionary[int, Node3D] = {}

func _rubble_view(r: HouseEvent) -> void:
	var on: bool = r.is_active() and r.target >= 0
	var v: Node3D = _rubble_views.get(r.index, null)
	if v == null:
		if not on:
			return
		v = Node3D.new()
		var wood := View3D.toon(View3D.mat(Color(0.47, 0.31, 0.22)))
		var dark := View3D.mat(Color(0.3, 0.2, 0.14))
		var w: MeshInstance3D = View3D.box(v, Vector3(-0.5, 0.0, -0.22), Vector3(0.5, 0.36, 0.22), wood)
		w.rotation.z = 0.35
		View3D.box(v, Vector3(-0.35, 0.05, 0.22), Vector3(0.3, 0.3, 0.24), dark).rotation.z = 0.35
		for k: int in 3:
			var b: MeshInstance3D = View3D.box(v, Vector3(-0.4, -0.02, -0.03), Vector3(0.4, 0.03, 0.03), wood)
			b.position = Vector3(-0.3 + 0.3 * k, 0.04, 0.25 - 0.15 * k)
			b.rotation.y = 0.6 * (k - 1)
		_actors.add_child(v)
		_rubble_views[r.index] = v
	v.visible = on
	if on:
		v.position = Vector3(View3D.m(r.spot.x), -View3D.m(r.spot.y), diorama.walk_z(r.spot, r.lane, HouseLayout.STAIR_BAND + 0.25))


## A stormy night (host): thunder now and then; right after a clap the
## monsters hear nothing for a moment (drop things under the thunder!).
func _thunder(delta: float) -> void:
	if night == null or not night.thunder or director.intro_active():
		return
	_thunder_t -= delta
	if _thunder_t > 0.0:
		return
	_thunder_t = randf_range(night.thunder_min, night.thunder_max)
	var e: Dictionary = {"type": &"thunder", "position": layout.attic_point()}
	dispatch([e])
	if net != null:
		net.forward_event(e)


## The journal (Journal, Company._record_journal): what this screen's movers
## did, the monsters met and who caught them.
var _caught_by: PackedStringArray = PackedStringArray()
var _item_pings: int = 0

func _journal(r: ShiftResult, won: bool, left_early: bool) -> void:
	for ms: MonsterSim in monsters:
		if ms.wakes > 0 and not r.monsters_met.has(String(ms.data.id)):
			r.monsters_met.append(String(ms.data.id))
	r.caught_by = _caught_by
	var feats := PackedStringArray()
	var add := func(id: String) -> void:
		if not feats.has(id):
			feats.append(id)
	for m: MoverState in local_players:
		if m.hides_used > 0 and m.times_hunted > 0:
			add.call("hid")
		if m.rescues > 0:
			add.call("rescue")
	if int(_playtest.get("high_fives", 0)) > 0:
		add.call("high_five")
	for it: ItemState in sim.items:
		if it.delivered and not it.decoy and house.treasure != null and it.data == house.treasure:
			add.call("treasure")
		if it.delivered and not it.decoy and it.data.collectible:
			r.collected.append(String(it.data.id))
			add.call("collector")
	if rush == 2 and not _crew_out():
		add.call("rush")
	for d: Variant in _playtest.get("events_done", []):
		if (d as Dictionary).get("id", "") == "stair_rubble" and (d as Dictionary).get("fixed", false):
			add.call("rubble")
	if night != null and night.thunder and r.money > 0:
		add.call("storm")
	if r.stuns == 0 and r.money > 0:
		add.call("spotless")
	if won and not left_early:
		add.call("full_house")
	r.feats = feats
	# Counts for the challenges of the week (Journal.CHALLENGES).
	var fixed: int = 0
	for d: Variant in _playtest.get("events_done", []):
		fixed += int((d as Dictionary).get("fixed", false))
	r.stats = {"high_fives": int(_playtest.get("high_fives", 0)), "hides": int(_playtest.get("hides", 0)),
		"money": r.money, "treasure": int(feats.has("treasure")), "spotless": int(feats.has("spotless")),
		"revives": int(_playtest.get("revives", 0)), "item_pings": _item_pings, "events_fixed": fixed,
		"full_house": int(feats.has("full_house"))}
