class_name InvitePopup
extends CanvasLayer
## In-game popup for a Steam invite: "<friend> calls you into a shift" with
## Accept / Later. Lives under GameManager, so it shows on any screen (menu,
## garage, even a solo shift). Accept joins the lobby; GameManager does the rest.

const SHOW_TIME: float = 25.0

var _panel: PanelContainer
var _text: Label
var _lobby: int = 0
var _left: float = 0.0


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	EventBus.steam_invite_received.connect(show_invite)


func show_invite(friend_id: int, lobby_id: int) -> void:
	_lobby = lobby_id
	_left = SHOW_TIME
	var who: String = SteamService.friend_name(friend_id)
	_text.text = tr("%s зовёт тебя в смену") % (who if not who.is_empty() else tr("Друг"))
	_panel.visible = true


func _process(delta: float) -> void:
	if not _panel.visible:
		return
	_left -= delta
	if _left <= 0.0:
		_panel.visible = false


func _accept() -> void:
	_panel.visible = false
	SteamService.join_lobby(_lobby)


func _build() -> void:
	var anchor := Control.new()
	anchor.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(anchor)
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.position = Vector2(-420, 130)
	_panel.custom_minimum_size = Vector2(400, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.15, 0.96)
	sb.border_color = Color(1.0, 0.71, 0.27)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(14)
	_panel.add_theme_stylebox_override(&"panel", sb)
	anchor.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 10)
	_panel.add_child(col)
	var head := Label.new()
	head.text = tr("Приглашение Steam")
	head.add_theme_color_override(&"font_color", Color(1.0, 0.71, 0.27))
	col.add_child(head)
	_text = Label.new()
	_text.add_theme_font_size_override(&"font_size", 18)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	col.add_child(row)
	var yes := Button.new()
	yes.text = tr("Принять")
	yes.custom_minimum_size = Vector2(0, 38)
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	yes.pressed.connect(_accept)
	row.add_child(yes)
	var no := Button.new()
	no.text = tr("Позже")
	no.custom_minimum_size = Vector2(0, 38)
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no.pressed.connect(func() -> void: _panel.visible = false)
	row.add_child(no)
