extends Control
## Main menu (layout after our Please Stay Dead menu, in the cartoon-suburbia
## palette). Centre column: the breathing title, the big "Играть" (solo with
## Bob), two on one screen, online through Steam, "Персонаж" (WardrobeScreen),
## settings, quit. Right: a glass panel with your mover spinning on a stage.
## Bottom left: cash and week; bottom right: text links (credits, wishlist in
## the demo). Background: assets/shaders/menu_background.gdshader. Every mode
## goes through the garage hub; online opens a friends-only Steam lobby there.

## The title breathes: scale amplitude and period (s).
const TITLE_PULSE: float = 0.025
const TITLE_PERIOD: float = 3.2

var _settings: SettingsPanel
var _title: Label
var _bg: ColorRect
var _mirror: OutfitPreview
var _money: Label
var _time: float = 0.0


func _ready() -> void:
	_bg = ColorRect.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/menu_background.gdshader")
	_bg.material = m
	add_child(_bg)

	# Centre column.
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER_TOP)
	col.offset_left = -330
	col.offset_right = 330
	col.offset_top = 40
	col.add_theme_constant_override(&"separation", 12)
	add_child(col)
	_title = UiTheme.title(tr("Грузчики").to_upper(), 96)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	var sub := UiTheme.title(tr("Вывезите всё до рассвета. Тихо!"), 22, UiTheme.CREAM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	if GameManager.demo:
		var badge := UiTheme.title(tr("ДЕМО"), 20, UiTheme.CORAL)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(badge)
	var gap := Control.new()
	gap.custom_minimum_size.y = 18
	col.add_child(gap)
	# The buttons: a narrower column under the title.
	var holder := CenterContainer.new()
	col.add_child(holder)
	var buttons := VBoxContainer.new()
	buttons.custom_minimum_size.x = 400
	buttons.add_theme_constant_override(&"separation", 12)
	holder.add_child(buttons)

	var play := _button(buttons, tr("Играть"), tr("Ты и бот Боб. Боб ходит медленно."), true)
	play.pressed.connect(func() -> void: _play(GameManager.Mode.SOLO))
	var couch := _button(buttons, tr("Вдвоём на одном экране"), tr("Второй игрок: стрелки или второй геймпад"))
	couch.pressed.connect(func() -> void: _play(GameManager.Mode.LOCAL))
	var online := _button(buttons, tr("Онлайн — Steam (1–4)"), tr("Только друзья Steam: приглашение или «Присоединиться»"))
	online.pressed.connect(GameManager.start_online)
	if not SteamService.available:
		online.disabled = true
		online.tooltip_text = tr("Нужен запущенный Steam")
	var dress := _button(buttons, tr("Персонаж"), tr("Внешность и одежда твоего грузчика"))
	dress.pressed.connect(func() -> void: _open_wardrobe(dress))
	var settings := _button(buttons, tr("Настройки"), "")
	settings.pressed.connect(func() -> void: _settings.open())
	var quit := _button(buttons, tr("Выход"), "")
	quit.pressed.connect(func() -> void: get_tree().quit())

	# Right: your mover on a stage.
	var side := PanelContainer.new()
	UiTheme.glass(side)
	side.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	side.offset_left = -360
	side.offset_right = -48
	side.offset_top = -250
	side.offset_bottom = 250
	add_child(side)
	var scol := VBoxContainer.new()
	scol.add_theme_constant_override(&"separation", 10)
	side.add_child(scol)
	scol.add_child(UiTheme.heading(tr("Твой грузчик")))
	_mirror = OutfitPreview.new()
	_mirror.showcase = true
	_mirror.outfit_ids = SaveManager.data.outfit
	_mirror.tint = House.PLAYER_COLORS[0]
	_mirror.custom_minimum_size = Vector2(270, 340)
	_mirror.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scol.add_child(_mirror)
	var change := Button.new()
	change.text = tr("Изменить")
	UiTheme.menu_button(change, false, 18)
	change.pressed.connect(func() -> void: _open_wardrobe(change))
	scol.add_child(change)

	# Bottom left: the company.
	_money = UiTheme.title("", 20, UiTheme.MINT)
	_money.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_money.offset_left = 32
	_money.offset_top = -56
	_money.offset_bottom = -24
	add_child(_money)
	_update_money()

	# Bottom right: text links.
	var links := HBoxContainer.new()
	links.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	links.offset_left = -520
	links.offset_right = -24
	links.offset_top = -56
	links.offset_bottom = -20
	links.alignment = BoxContainer.ALIGNMENT_END
	links.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(links)
	if GameManager.demo:
		var wish := Button.new()
		wish.text = tr("В список желаемого ★")
		wish.tooltip_text = tr("Полная игра: больше домов, монстров и случайные адреса")
		UiTheme.link_button(wish)
		wish.add_theme_color_override(&"font_color", UiTheme.BUTTER)
		wish.pressed.connect(SteamService.open_store_page)
		links.add_child(wish)
	var credits := Button.new()
	credits.text = tr("Авторы")
	UiTheme.link_button(credits)
	credits.pressed.connect(GameManager.go_to_credits)
	links.add_child(credits)

	_settings = SettingsPanel.new()
	_settings.visible = false
	_settings.closed.connect(func() -> void: settings.grab_focus())
	add_child(_settings)
	resized.connect(_on_resized)
	_on_resized.call_deferred()
	play.grab_focus()


func _process(delta: float) -> void:
	_time += delta
	_title.pivot_offset = _title.size * 0.5
	_title.scale = Vector2.ONE * (1.0 + TITLE_PULSE * sin(_time * TAU / TITLE_PERIOD))
	_title.rotation = deg_to_rad(1.2 * sin(_time * TAU / (TITLE_PERIOD * 2.0)))


## The backdrop needs the screen's aspect and where the title is (its halo).
func _on_resized() -> void:
	var mat: ShaderMaterial = _bg.material
	mat.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	mat.set_shader_parameter("halo_centre", (_title.global_position + _title.size * 0.5) / size)


func _update_money() -> void:
	var save: SaveData = SaveManager.data
	_money.text = tr("Касса: $%d") % save.money + "   ·   " + tr("Неделя %d") % save.week


func _open_wardrobe(back_to: Button) -> void:
	var w := WardrobeScreen.new()
	w.closed.connect(func() -> void:
		_mirror.refresh(SaveManager.data.outfit, House.PLAYER_COLORS[0])
		_update_money()
		back_to.grab_focus())
	add_child(w)


func _play(mode: GameManager.Mode) -> void:
	GameManager.mode = mode
	GameManager.go_to_garage()


func _button(parent: Control, text: String, hint: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = hint
	b.custom_minimum_size = Vector2(0, 64 if primary else 50)
	UiTheme.menu_button(b, primary, 30 if primary else 20)
	parent.add_child(b)
	return b
