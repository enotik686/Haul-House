extends Control
## Multiplayer lobby. With Steam: create a friends-only Steam lobby and invite
## friends through the overlay (they can also drop into a running shift).
## Without Steam (or for the local test): host or join by address, with an
## artificial latency. The host starts the shift for everyone.

const HOUSE_PATH: String = "res://resources/houses/family_house.tres"
## One-way latency presets, ms. Jitter is a fifth of the latency.
const LATENCIES: Array[int] = [0, 50, 100, 150, 200]

@onready var _col: VBoxContainer = %Column

var _address: LineEdit
var _latency: OptionButton
var _host: Button
var _join: Button
var _start: Button
var _status: Label
var _steam_create: Button
var _steam_invite: Button
var _members: Label


func _ready() -> void:
	_build()
	EventBus.net_peer_joined.connect(func(_id: int) -> void: _refresh())
	EventBus.net_peer_left.connect(func(_id: int) -> void: _refresh())
	EventBus.net_connected.connect(_refresh)
	EventBus.net_failed.connect(func() -> void: _status.text = tr("Не удалось подключиться"))
	EventBus.net_closed.connect(func() -> void: _status.text = tr("Хост закрыл игру"))
	EventBus.steam_lobby_created.connect(func(_id: int) -> void: _refresh())
	EventBus.steam_lobby_joined.connect(func(_id: int, _owner: bool) -> void: _refresh())
	EventBus.steam_lobby_members_changed.connect(func(_id: int) -> void: _refresh())
	EventBus.steam_lobby_failed.connect(func() -> void: _status.text = tr("Steam: не удалось создать или открыть лобби"))
	_refresh()


func _build() -> void:
	var title := Label.new()
	title.text = tr("Игра с друзьями")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 36)
	title.add_theme_color_override(&"font_color", Color(1.0, 0.71, 0.27))
	_col.add_child(title)

	if SteamService.available:
		_steam_create = _button(tr("Создать лобби Steam"))
		_steam_create.pressed.connect(SteamService.create_lobby)
		_steam_invite = _button(tr("Пригласить друзей"))
		_steam_invite.pressed.connect(SteamService.invite_friends)
		_members = Label.new()
		_members.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_col.add_child(_members)
		var local := Label.new()
		local.text = tr("Локальный тест")
		local.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		local.add_theme_color_override(&"font_color", Color(0.58, 0.63, 0.75))
		_col.add_child(local)

	_address = LineEdit.new()
	_address.text = "127.0.0.1"
	_address.placeholder_text = tr("Адрес хоста")
	_col.add_child(_address)

	_latency = OptionButton.new()
	for ms: int in LATENCIES:
		_latency.add_item(tr("Задержка %d мс") % ms)
	_latency.select(LATENCIES.find(150))
	_latency.item_selected.connect(func(_i: int) -> void: _apply_latency())
	_col.add_child(_latency)
	_apply_latency()

	_host = _button(tr("Создать игру"))
	_host.pressed.connect(func() -> void:
		var err: Error = NetService.host()
		_status.text = tr("Ждём второго игрока…") if err == OK else tr("Ошибка: %s") % error_string(err)
		_refresh())
	_join = _button(tr("Подключиться"))
	_join.pressed.connect(func() -> void:
		var err: Error = NetService.join(_address.text.strip_edges())
		_status.text = tr("Подключаемся…") if err == OK else tr("Ошибка: %s") % error_string(err))
	_start = _button(tr("Начать смену"))
	_start.pressed.connect(_on_start)
	var back := _button(tr("Назад"))
	back.pressed.connect(func() -> void:
		NetService.close()
		SteamService.leave_lobby()
		GameManager.go_to_menu())

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_color_override(&"font_color", Color(0.58, 0.63, 0.75))
	_col.add_child(_status)


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 44)
	_col.add_child(b)
	return b


func _apply_latency() -> void:
	var ms: int = LATENCIES[_latency.selected]
	NetService.latency_ms = ms
	NetService.jitter_ms = ms * 0.2


func _refresh() -> void:
	var online: bool = NetService.is_online()
	var count: int = NetService.peer_ids().size()
	_host.disabled = online
	_join.disabled = online
	_start.disabled = not (NetService.is_host() and count >= 2)
	if online:
		_status.text = tr("Игроков в лобби: %d") % count
	if _steam_create != null:
		var in_lobby: bool = SteamService.lobby_id != 0
		_steam_create.disabled = online or in_lobby
		_steam_invite.disabled = not in_lobby
		var names: PackedStringArray = []
		for m: Dictionary in SteamService.lobby_members():
			names.append(m["name"])
		_members.text = ", ".join(names)


func _on_start() -> void:
	GameManager.start_net_shift(load(HOUSE_PATH) as HouseData)
