class_name OutfitPreview
extends SubViewportContainer
## The garage mirror: the same 3D toy figure as in the house (Character3D) in
## its outfit, on a little lit stage of its own, walking in place and turning
## around now and then. `showcase`: standing on the stage instead, turning
## slowly; drag with the mouse to spin it (the wardrobe and the main menu).

var pieces: Dictionary[StringName, CosmeticData] = {}
var tint: Color = Color(0.31, 0.63, 1.0)
var outfit_ids: Dictionary[StringName, StringName] = {}
var showcase: bool = false
## Showcase only: turn slowly by itself (the main menu); off = only the player turns it.
var auto_spin: bool = true

var _figure: Character3D
var _mover := MoverState.new()
var _t: float = 0.0
var _pivot := Node3D.new()
## Cancels the figure's own row offset so it stands (and spins) on the stage.
var _inner := Node3D.new()
var _spin: float = -0.5
var _drag_time: float = -10.0


func _init() -> void:
	custom_minimum_size = Vector2(190, 230)
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	add_child(vp)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0, 0.55, 2.9)
	vp.add_child(cam)
	cam.look_at(Vector3(0, 0.42, -0.6), Vector3.UP)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 30, 0)
	key.light_energy = 1.3
	vp.add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-1.2, 1.0, 1.0)
	fill.light_color = Color(0.6, 0.7, 1.0)
	fill.light_energy = 0.8
	vp.add_child(fill)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.52, 0.6)
	env.background_mode = Environment.BG_CLEAR_COLOR
	we.environment = env
	vp.add_child(we)
	# A round wooden stage.
	var stage := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.42
	cyl.bottom_radius = 0.45
	cyl.height = 0.06
	stage.mesh = cyl
	stage.material_override = View3D.mat(Color(0.42, 0.29, 0.2), 0.6)
	stage.position = Vector3(0, -0.03, 0)
	_pivot.add_child(stage)
	_figure = Character3D.new()
	vp.add_child(_pivot)
	_pivot.add_child(_inner)
	_inner.add_child(_figure)
	if showcase:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_DRAG
	_figure.setup(_mover, tint, "")
	_figure.pieces = pieces
	_figure.set_outfit(outfit_ids)


## Puts on another outfit / seat colour without rebuilding the stage.
func refresh(ids: Dictionary[StringName, StringName], p_tint: Color) -> void:
	outfit_ids = ids
	tint = p_tint
	if _figure != null:
		_figure.color = p_tint
		_figure.set_outfit(ids)


func _gui_input(event: InputEvent) -> void:
	if showcase and event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		_spin += (event as InputEventMouseMotion).relative.x * 0.012
		_drag_time = _t


func _process(delta: float) -> void:
	_t += delta
	if _figure != null:
		_inner.position = Vector3(-_figure.position.x, 0.0, -_figure.position.z)
	if showcase:
		# Standing; spins slowly unless it was just dragged.
		if auto_spin and _t - _drag_time > 2.0:
			_spin += delta * 0.35
		_pivot.rotation.y = _spin
		_mover.vel = Vector2.ZERO
		_mover.face = 1
		_mover.grounded = true
		return
	# Walk in place, turning around every few seconds.
	_mover.face = 1 if fmod(_t, 6.0) < 3.0 else -1
	_mover.vel.x = 40.0
	_mover.grounded = true
	_mover.pos = Vector2.ZERO
