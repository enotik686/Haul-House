extends Node
## GodotSteam wrapper. Every call is a no-op when the GodotSteam extension or
## the Steam client is missing, so the editor, tests and non-Steam builds run.
## The Steam singleton is reached dynamically (Engine.get_singleton) so no
## script depends on the extension being loaded.
##
## Lobbies: friends-only, up to 4. The owner hosts the game over
## SteamMultiplayerPeer (see NetService.host_steam / join_steam). Friends join
## through the overlay invite or "Join game" (join_requested, or the
## +connect_lobby launch argument). Lifecycle goes out on EventBus (steam_*).

## App id lives in project settings; 480 (Spacewar) is Valve's test app.
const APP_ID_SETTING: String = "haul_house/steam/app_id"
const LOBBY_MAX: int = 4
const CLOUD_SAVE: String = "save.json"
## Steamworks result codes we check.
const RESULT_OK: int = 1
const LOBBY_ENTER_SUCCESS: int = 1
const PERSONA_OFFLINE: int = 0

var available: bool = false
var steam_id: int = 0
## Current lobby, 0 = none.
var lobby_id: int = 0

var _steam: Object


func _ready() -> void:
	# Headless runs (tests, CI) never touch Steam.
	if not Engine.has_singleton("Steam") or DisplayServer.get_name() == "headless":
		return
	_steam = Engine.get_singleton("Steam")
	var app_id: int = ProjectSettings.get_setting(APP_ID_SETTING, 480)
	# embed_callbacks = true: GodotSteam pumps Steam callbacks every frame.
	var init: Dictionary = _steam.steamInitEx(app_id, true)
	if int(init.get("status", -1)) != 0:
		print_verbose("Steam not available: %s" % init.get("verbal", "?"))
		_steam = null
		return
	available = true
	steam_id = _steam.getSteamID()
	_steam.lobby_created.connect(_on_lobby_created)
	_steam.lobby_joined.connect(_on_lobby_joined)
	_steam.join_requested.connect(_on_join_requested)
	_steam.lobby_invite.connect(func(inviter: int, lobby: int, _game: int) -> void:
		if lobby != lobby_id:
			EventBus.steam_invite_received.emit(inviter, lobby))
	_steam.lobby_chat_update.connect(func(id: int, _changed: int, _by: int, _state: int) -> void:
		if id == lobby_id:
			EventBus.steam_lobby_members_changed.emit(id))
	_steam.leaderboard_find_result.connect(_on_board_found)
	_steam.leaderboard_scores_downloaded.connect(_on_board_scores)
	_join_from_command_line.call_deferred()


func player_name() -> String:
	return _steam.getPersonaName() if available else ""


func friend_name(id: int) -> String:
	return _steam.getFriendPersonaName(id) if available else ""


func create_lobby() -> void:
	if not available:
		return
	var friends_only: int = ClassDB.class_get_integer_constant(&"Steam", &"LOBBY_TYPE_FRIENDS_ONLY")
	_steam.createLobby(friends_only, LOBBY_MAX)


func join_lobby(id: int) -> void:
	if available and id != 0 and id != lobby_id:
		leave_lobby()
		_steam.joinLobby(id)


func leave_lobby() -> void:
	if available and lobby_id != 0:
		_steam.leaveLobby(lobby_id)
		clear_rich_presence()
	lobby_id = 0


func is_lobby_owner() -> bool:
	return available and lobby_id != 0 and _steam.getLobbyOwner(lobby_id) == steam_id


## Opens the Steam overlay's "invite friends" dialog for the current lobby.
func invite_friends() -> void:
	if available and lobby_id != 0:
		_steam.activateGameOverlayInviteDialog(lobby_id)


## Sends a Steam invite for the current lobby to one friend (they get the
## in-game popup, or a Steam notification when the game is closed).
func invite_friend(friend_id: int) -> bool:
	if not available or lobby_id == 0:
		return false
	return _steam.inviteUserToLobby(lobby_id, friend_id)


## Friends for the invite window: [{id, name, online, in_game}], playing this
## game first, then online, then offline; sorted by name inside each group.
func friends() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not available:
		return out
	var flags: int = ClassDB.class_get_integer_constant(&"Steam", &"FRIEND_FLAG_IMMEDIATE")
	var app_id: int = ProjectSettings.get_setting(APP_ID_SETTING, 480)
	for i: int in _steam.getFriendCount(flags):
		var id: int = _steam.getFriendByIndex(i, flags)
		var game: Variant = _steam.getFriendGamePlayed(id)
		var in_game: bool = game is Dictionary and int((game as Dictionary).get("id", 0)) == app_id
		out.append({
			"id": id, "name": friend_name(id),
			"online": int(_steam.getFriendPersonaState(id)) != PERSONA_OFFLINE, "in_game": in_game,
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: int = 0 if a["in_game"] else (1 if a["online"] else 2)
		var rb: int = 0 if b["in_game"] else (1 if b["online"] else 2)
		if ra != rb:
			return ra < rb
		return String(a["name"]).naturalnocasecmp_to(String(b["name"])) < 0)
	return out


## [{id, name}] of everyone in the current lobby.
func lobby_members() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not available or lobby_id == 0:
		return out
	for i: int in _steam.getNumLobbyMembers(lobby_id):
		var id: int = _steam.getLobbyMemberByIndex(lobby_id, i)
		out.append({"id": id, "name": friend_name(id)})
	return out


func unlock_achievement(id: String) -> void:
	if not available:
		return
	_steam.setAchievement(id)
	_steam.storeStats()


## Achievement ids as configured in Steamworks for the real app.
const ACH_FIRST_HAUL: String = "first_haul"
const ACH_THREE_STARS: String = "three_stars"
const ACH_QUIET_NIGHT: String = "quiet_night"


## Unlocks what a finished shift earned.
func on_shift_result(r: ShiftResult) -> void:
	if r.delivered_count > 0:
		unlock_achievement(ACH_FIRST_HAUL)
	if r.stars >= 3:
		unlock_achievement(ACH_THREE_STARS)
	if r.won and r.wakes == 0:
		unlock_achievement(ACH_QUIET_NIGHT)


## House of the day leaderboards ("daily_<day>", biggest money first).
## Steam answers asynchronously: find the board, then upload or download.
signal daily_scores(day: int, entries: Array)
var _board_day: int = -1
var _board_handle: int = 0
var _board_then: Callable


func submit_daily(day: int, money: int) -> void:
	_with_board(day, func() -> void:
		_steam.uploadLeaderboardScore(money, true, PackedInt32Array(), _board_handle))


## Asks for the top `count` of the day; answers with `daily_scores`
## [{name, money, rank}] (nothing without Steam).
func request_daily(day: int, count: int = 5) -> void:
	_with_board(day, func() -> void:
		_steam.downloadLeaderboardEntries(1, count, 0, _board_handle))


func _with_board(day: int, then: Callable) -> void:
	if not available:
		return
	if day == _board_day and _board_handle != 0:
		then.call()
		return
	_board_day = day
	_board_handle = 0
	_board_then = then
	# Descending (2), numeric (1).
	_steam.findOrCreateLeaderboard("daily_%d" % day, 2, 1)


func _on_board_found(handle: int, found: int) -> void:
	if found == 0 or handle == 0:
		return
	_board_handle = handle
	if _board_then.is_valid():
		_board_then.call()
		_board_then = Callable()


func _on_board_scores(_message: String, _handle: int, result: Array) -> void:
	var out: Array = []
	for e: Dictionary in result:
		out.append({"name": friend_name(int(e.get("steam_id", 0))), "money": int(e.get("score", 0)), "rank": int(e.get("global_rank", 0))})
	daily_scores.emit(_board_day, out)


## The full game's store page (the Steam overlay, else the browser): the
## demo's wishlist button. App id = project setting haul_house/steam/full_app_id.
func open_store_page() -> void:
	var id: int = ProjectSettings.get_setting("haul_house/steam/full_app_id", ProjectSettings.get_setting(APP_ID_SETTING, 480))
	if available:
		_steam.activateGameOverlayToStore(id, 0)
	else:
		OS.shell_open("https://store.steampowered.com/app/%d" % id)


## Adds a picture (a PNG on disk) to the player's Steam screenshot library.
func add_screenshot(path: String, width: int, height: int) -> void:
	if not available:
		return
	_steam.addScreenshotToLibrary(path, "", width, height)


func set_rich_presence(key: String, value: String) -> void:
	if available:
		_steam.setRichPresence(key, value)


func clear_rich_presence() -> void:
	if available:
		_steam.clearRichPresence()


## Mirrors the local save into Steam Cloud.
func on_save_written(path: String) -> void:
	if not available:
		return
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if not bytes.is_empty():
		_steam.fileWrite(CLOUD_SAVE, bytes, bytes.size())


## The cloud copy of the save as text, "" if there is none.
func read_cloud_save() -> String:
	if not available or not _steam.fileExists(CLOUD_SAVE):
		return ""
	var size: int = _steam.getFileSize(CLOUD_SAVE)
	var result: Variant = _steam.fileRead(CLOUD_SAVE, size)
	var buf: PackedByteArray = result.get("buf", PackedByteArray()) if result is Dictionary else PackedByteArray()
	return buf.get_string_from_utf8()


func _on_lobby_created(result: int, id: int) -> void:
	if result != RESULT_OK:
		EventBus.steam_lobby_failed.emit()
		return
	lobby_id = id
	_steam.setLobbyData(id, "name", player_name())
	_steam.setLobbyJoinable(id, true)
	# Lets friends use "Join game" from the Steam friends list.
	set_rich_presence("connect", "+connect_lobby %d" % id)
	EventBus.steam_lobby_created.emit(id)


func _on_lobby_joined(id: int, _permissions: int, _locked: bool, response: int) -> void:
	if response != LOBBY_ENTER_SUCCESS:
		EventBus.steam_lobby_failed.emit()
		return
	lobby_id = id
	set_rich_presence("connect", "+connect_lobby %d" % id)
	EventBus.steam_lobby_joined.emit(id, _steam.getLobbyOwner(id) == steam_id)


func _on_join_requested(id: int, _friend: int) -> void:
	join_lobby(id)


## Launched from a friend's "Join game": the lobby id comes on the command line.
func _join_from_command_line() -> void:
	var args: PackedStringArray = OS.get_cmdline_args()
	var i: int = args.find("+connect_lobby")
	if i >= 0 and i + 1 < args.size():
		join_lobby(args[i + 1].to_int())
