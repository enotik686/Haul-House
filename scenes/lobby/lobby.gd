extends Control
## Network test lobby (Phase 5): host or join on this PC, pick an artificial
## latency, the host starts the shift for everyone. Phase 6 replaces the
## address field with Steam lobbies and invites.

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


func _ready() -> void:
	_build()
	NetService.received.connect(_on_received)
	EventBus.net_peer_joined.connect(func(_id: int) -> void: _refresh())
	EventBus.net_peer_left.connect(func(_id: int) -> void: _refresh())
	EventBus.net_connected.connect(_refresh)
	EventBus.net_failed.connect(func() -> void: _status.text = tr("Не удалось подключиться"))
	EventBus.net_closed.connect(func() -> void: _status.text = tr("Хост закрыл игру"))
	_refresh()


func _build() -> void:
	var title := Label.new()
	title.text = tr("Сетевой тест")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 36)
	title.add_theme_color_override(&"font_color", Color(1.0, 0.71, 0.27))
	_col.add_child(title)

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


func _on_start() -> void:
	NetService.send(0, &"start", {"house": HOUSE_PATH}, true)
	GameManager.start_shift(load(HOUSE_PATH) as HouseData)


func _on_received(_from: int, kind: StringName, data: Variant) -> void:
	if kind == &"start" and not NetService.is_host():
		GameManager.start_shift(load(data["house"]) as HouseData)
