extends Node3D
## Xbox 360 Neon: неоновые фигуры рендерятся в src SubViewport (half res),
## два SubViewport работают ping-pong: каждый кадр смешивает источник с
## предыдущим кадром фидбека (зум + вращение + затухание + swirl от свайпа).
## Готовый фидбек показывается на кваде перед камерой — glow из WorldEnvironment.

const FEEDBACK_SHADER = preload("res://shaders/neon_feedback.gdshader")
const SHAPE_SHADER = preload("res://shaders/neon_shape.gdshader")

var _src_view: SubViewport
var _src_camera: Camera3D
var _camera: Camera3D
var _fb: Array[SubViewport] = []
var _fb_materials: Array[ShaderMaterial] = []
var _shape_materials: Array[ShaderMaterial] = []
var _display_quad: MeshInstance3D
var _display_material: StandardMaterial3D
var _frame := 0
var _swirl := 0.0
var _flash := 0.0
var _active := false


func setup(camera: Camera3D) -> void:
	_camera = camera
	_build_source()
	_build_feedback()
	_build_display()
	set_active(false)


func _build_source() -> void:
	_src_view = SubViewport.new()
	_src_view.own_world_3d = true
	_src_view.size = Vector2i(640, 360)
	_src_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_src_view)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_src_view.add_child(world_env)

	_src_camera = Camera3D.new()
	_src_camera.position = Vector3(0.0, 0.0, 2.5)
	_src_camera.current = true
	_src_view.add_child(_src_camera)

	var torus := TorusMesh.new()
	torus.inner_radius = 0.5
	torus.outer_radius = 0.75
	_add_shape(torus, Color(0.2, 1.5, 3.0)).rotation.x = PI * 0.5
	var bar := BoxMesh.new()
	bar.size = Vector3(0.04, 1.8, 0.04)
	for i in 6:
		var mi := _add_shape(bar, Color(3.0, 0.4, 1.2))
		mi.rotation.z = TAU * float(i) / 6.0


func _add_shape(mesh: Mesh, color: Color) -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = SHAPE_SHADER
	mat.set_shader_parameter("neon_color", color)
	_shape_materials.append(mat)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = mesh
	mesh_instance.material_override = mat
	_src_view.add_child(mesh_instance)
	return mesh_instance


func _build_feedback() -> void:
	for i in 2:
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.size = Vector2i(640, 360)
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(vp)
		var rect := ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		var mat := ShaderMaterial.new()
		mat.shader = FEEDBACK_SHADER
		rect.material = mat
		vp.add_child(rect)
		_fb.append(vp)
		_fb_materials.append(mat)


func _build_display() -> void:
	_display_material = StandardMaterial3D.new()
	_display_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var quad := QuadMesh.new()
	_display_quad = MeshInstance3D.new()
	_display_quad.mesh = quad
	_display_quad.material_override = _display_material
	_display_quad.position = Vector3(0.0, 0.0, -1.0)
	_display_quad.visible = false
	_camera.add_child(_display_quad)


func set_active(value: bool) -> void:
	_active = value
	_display_quad.visible = value
	set_process(value)
	if value:
		_frame = 0


func resize(new_size: Vector2) -> void:
	var half := Vector2i(
		maxi(int(new_size.x * 0.5), 320),
		maxi(int(new_size.y * 0.5), 180))
	_src_view.size = half
	for vp in _fb:
		vp.size = half
	var dist := 1.0
	var h := 2.0 * tan(deg_to_rad(_camera.fov * 0.5)) * dist
	var aspect := new_size.x / new_size.y
	(_display_quad.mesh as QuadMesh).size = Vector2(h * aspect * 1.02, h * 1.02)


func add_swirl(amount: float) -> void:
	_swirl = clampf(_swirl + amount, -0.08, 0.08)


func flash() -> void:
	_flash = 1.0


func _process(delta: float) -> void:
	if not _active:
		return
	_frame += 1
	_swirl = move_toward(_swirl, 0.0, delta * 0.05)
	_flash = move_toward(_flash, 0.0, delta * 2.0)
	_src_camera.rotation.y += delta * 0.3
	_src_camera.rotation.x = sin(_frame * 0.01) * 0.2
	for mat in _shape_materials:
		mat.set_shader_parameter("flash", _flash)
		AudioAnalyzer.push_to_material(mat)
	# Ping-pong: рендерим только один буфер за кадр, второй — источник
	# предыдущего кадра (содержит кадр N-1).
	var next_index := _frame % 2
	var next_fb: SubViewport = _fb[next_index]
	var prev_fb: SubViewport = _fb[1 - next_index]
	var mat: ShaderMaterial = _fb_materials[next_index]
	mat.set_shader_parameter("screen_tex", _src_view.get_texture())
	mat.set_shader_parameter("prev_tex", prev_fb.get_texture())
	mat.set_shader_parameter("swirl", _swirl)
	AudioAnalyzer.push_to_material(mat)
	next_fb.render_target_update_mode = SubViewport.UPDATE_ONCE
	_display_material.albedo_texture = next_fb.get_texture()
