class_name CrewPhoto
extends SubViewport
## The crew photo at dawn: an offscreen little stage with the van, everyone in
## their outfit (Bob looking sheepish), whatever got broken in front, warm
## morning light, and a printed frame: house, date, week, money, stars, the top
## award. Rendered once; `taken` hands over the image (null when there is no
## renderer, e.g. headless). House starts it with the outro.

signal taken(image: Image)

const SIZE := Vector2i(1920, 1080)
const FRAME := Color(0.95, 0.92, 0.83)
const INK := Color(0.16, 0.13, 0.12)

## [{color: Color, outfit: Dictionary, name: String, bob: bool}]
var crew: Array[Dictionary] = []
## [{data: ItemData, integrity: float}] of delivered items.
var items: Array[Dictionary] = []
var house_name: String = ""
var accent: Color = Color(0.85, 0.66, 0.25)
var money: int = 0
var stars: int = 0
var award: String = ""
var week: int = 1

var _frames: int = 0


func _ready() -> void:
	size = SIZE
	own_world_3d = true
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_stage()
	_print_frame()


func _process(_delta: float) -> void:
	# A few frames for the models, shadows and the pose to settle, then shoot.
	_frames += 1
	if _frames == 8:
		var img: Image = null
		if DisplayServer.get_name() != "headless":
			img = get_texture().get_image()
		taken.emit(img)
		queue_free()


func _stage() -> void:
	var world := Node3D.new()
	add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = View3D.DAWN.lerp(View3D.DAWN_LIGHT, 0.5)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = View3D.DAWN_LIGHT
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = View3D.DAWN
	sun.light_energy = 1.4
	sun.rotation_degrees = Vector3(-25.0, 35.0, 0.0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-1.5, 1.6, 2.5)
	fill.light_color = Color(0.7, 0.75, 1.0)
	fill.light_energy = 0.6
	fill.omni_range = 8.0
	world.add_child(fill)
	# Grass and the van behind the crew.
	View3D.box(world, Vector3(-6, -0.05, -4), Vector3(6, 0.0, 3), View3D.mat(Color(0.3, 0.42, 0.24)))
	var van_path: String = "res://assets/models/vehicles/van.glb"
	if ResourceLoader.exists(van_path):
		var van: Node3D = (load(van_path) as PackedScene).instantiate()
		van.scale = Vector3.ONE * 1.1
		van.rotation_degrees.y = 90.0
		van.position = Vector3(0.9, 0.0, -1.6)
		world.add_child(van)
	# The crew in a row, Bob at the end.
	var n: int = crew.size()
	for i: int in n:
		var c: Dictionary = crew[i]
		var fig := Character3D.new()
		world.add_child(fig)
		var m := MoverState.new()
		m.face = 1 if i < n * 0.5 else -1
		# Character3D places itself from its mover every frame: put the mover
		# where the figure should stand (in a row), not only the node.
		var fx: float = (i - (n - 1) * 0.5) * 0.75
		m.pos = Vector2(fx / View3D.S, 0.0)
		fig.nudge_z = 0.2 - View3D.lane_z(0)
		fig.setup(m, c["color"], "")
		fig.set_outfit(c["outfit"])
		fig.forced_anim = &"emote-no" if c.get("bob", false) else (&"emote-yes" if i % 2 == 0 else &"idle")
		fig.position = Vector3(fx, 0.0, 0.2)
		fig.scale = Vector3.ONE * 1.1
		var label := Label3D.new()
		label.text = c["name"]
		label.font_size = 40
		label.pixel_size = 0.003
		label.modulate = c["color"].lightened(0.2)
		label.outline_size = 10
		label.position = fig.position + Vector3(0, 1.2, 0)
		world.add_child(label)
	# The damaged ones in front, like evidence.
	var broken: Array[Dictionary] = items.filter(func(e: Dictionary) -> bool: return e["integrity"] < 100.0)
	for k: int in mini(broken.size(), 4):
		var e: Dictionary = broken[k]
		var st := ItemState.new()
		st.data = e["data"]
		st.integrity = e["integrity"]
		var view := Item3D.new()
		world.add_child(view)
		view.setup(st)
		view.set_process(false)
		view.position = Vector3((k - (mini(broken.size(), 4) - 1) * 0.5) * 1.1, View3D.m(st.data.height) * 0.5, 1.2)
		view.scale = Vector3.ONE * 0.8
	var cam := Camera3D.new()
	cam.fov = 38.0
	cam.position = Vector3(0.0, 1.25, 5.2)
	world.add_child(cam)
	cam.look_at(Vector3(0.0, 0.55, 0.0), Vector3.UP)
	cam.make_current()


## The printed frame: a cream border and a caption strip at the bottom.
func _print_frame() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var w: float = SIZE.x
	var h: float = SIZE.y
	var border: float = 36.0
	var strip: float = 190.0
	for r: Rect2 in [Rect2(0, 0, w, border), Rect2(0, 0, border, h), Rect2(w - border, 0, border, h), Rect2(0, h - strip, w, strip)]:
		var cr := ColorRect.new()
		cr.color = FRAME
		cr.position = r.position
		cr.size = r.size
		layer.add_child(cr)
	var font: Font = load("res://assets/fonts/Neucha-Regular.ttf") if ResourceLoader.exists("res://assets/fonts/Neucha-Regular.ttf") else null
	var title := _text(layer, house_name, 64, accent.darkened(0.2), font)
	title.position = Vector2(border + 20, h - strip + 14)
	var date: String = Time.get_date_string_from_system()
	var line2: String = tr("Неделя %d  ·  %s  ·  выручка $%d") % [week, date, money]
	var sub := _text(layer, line2, 38, INK, font)
	sub.position = Vector2(border + 24, h - strip + 96)
	var st := _text(layer, "★".repeat(stars) + "☆".repeat(3 - stars), 72, Color(0.78, 0.12, 0.12), null)
	st.position = Vector2(w - 360, h - strip + 20)
	if not award.is_empty():
		var aw := _text(layer, award, 30, INK, font)
		aw.position = Vector2(w - 760, h - strip + 118)
		aw.size = Vector2(720, 60)
		aw.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var brand := _text(layer, tr("Грузоперевозки «Грузчики»"), 26, INK.lightened(0.3), font)
	brand.position = Vector2(border + 8, 4)


func _text(parent: Node, text: String, font_size: int, color: Color, font: Font) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", font_size)
	l.add_theme_color_override(&"font_color", color)
	if font != null:
		l.add_theme_font_override(&"font", font)
	parent.add_child(l)
	return l
