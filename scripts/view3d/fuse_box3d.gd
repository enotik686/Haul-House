class_name FuseBox3D
extends Node3D
## The fuse box on the back wall of its room (PowerGrid.fuse). A grey metal
## box with a lever and a lamp: green while the power is on, blinking orange
## during the warning, red with a glow and a "⚡ ЩИТОК" sign seen through the
## walls while the power is out, so the crew always knows where to go. The
## lever swings up as someone holds E there. View only.

var grid: PowerGrid
var _lamp_mat: StandardMaterial3D
var _lever: Node3D
var _glow: OmniLight3D
var _sign: Label3D
var _t: float = 0.0


func setup(p_grid: PowerGrid) -> void:
	grid = p_grid
	var fy: float = -View3D.m(grid.fuse.y)
	position = Vector3(View3D.m(grid.fuse.x), fy, View3D.lane_back(grid.fuse_lane) + 0.07)
	var metal := View3D.mat(Color(0.55, 0.58, 0.6), 0.5)
	View3D.box(self, Vector3(-0.14, 0.42, -0.04), Vector3(0.14, 0.78, 0.04), metal)
	View3D.box(self, Vector3(-0.12, 0.44, 0.04), Vector3(0.12, 0.76, 0.05), View3D.mat(Color(0.3, 0.32, 0.36)))
	# The cable going up the wall.
	View3D.box(self, Vector3(-0.015, 0.78, -0.03), Vector3(0.015, 1.6, 0.0), View3D.mat(Color(0.12, 0.12, 0.14)))
	_lever = Node3D.new()
	_lever.position = Vector3(0.05, 0.6, 0.06)
	add_child(_lever)
	View3D.box(_lever, Vector3(-0.015, -0.1, -0.015), Vector3(0.015, 0.0, 0.015), View3D.mat(Color(0.85, 0.2, 0.2)))
	_lamp_mat = View3D.glow(Color(0.3, 1.0, 0.4), 2.5)
	View3D.box(self, Vector3(-0.08, 0.68, 0.05), Vector3(-0.04, 0.72, 0.07), _lamp_mat)
	_glow = OmniLight3D.new()
	_glow.light_color = View3D.DANGER
	_glow.omni_range = 1.4
	_glow.position = Vector3(0, 0.7, 0.3)
	_glow.visible = false
	add_child(_glow)
	_sign = Label3D.new()
	_sign.text = tr("⚡ ЩИТОК")
	_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sign.pixel_size = 0.0032
	_sign.font_size = 40
	_sign.outline_size = 12
	_sign.outline_modulate = Color(0.05, 0.02, 0.02, 0.95)
	_sign.modulate = View3D.DANGER
	_sign.no_depth_test = true
	_sign.render_priority = 4
	_sign.position = Vector3(0, 1.15, 0.3)
	_sign.visible = false
	add_child(_sign)


func _process(delta: float) -> void:
	if grid == null:
		return
	_t += delta
	var blink: bool = fmod(_t, 0.5) < 0.25
	match grid.state:
		PowerGrid.State.WARNING:
			_set_lamp(Color(1.0, 0.6, 0.1) if blink else Color(0.2, 0.1, 0.0))
		PowerGrid.State.OUT:
			_set_lamp(View3D.DANGER if blink else Color(0.25, 0.02, 0.03))
		_:
			_set_lamp(Color(0.3, 1.0, 0.4))
	var out: bool = grid.state == PowerGrid.State.OUT
	_glow.visible = out
	_glow.light_energy = 0.6 + 0.4 * sin(_t * 6.0)
	_sign.visible = out
	_sign.modulate.a = 0.65 + 0.35 * sin(_t * 5.0)
	# Down (tripped) while out, up as the reset goes on; up when restored.
	var up: float = grid.progress if out else (0.0 if grid.state == PowerGrid.State.WARNING else 1.0)
	_lever.rotation.z = lerpf(PI * 0.8, 0.0, up)


func _set_lamp(c: Color) -> void:
	_lamp_mat.albedo_color = c
	_lamp_mat.emission = c
