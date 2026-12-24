extends Node3D
## PS3 Silk Waves (XMB): слои полупрозрачных шёлковых лент (PlaneMesh 64x32),
## деформируемых вершинным шейдером от частот, + лёгкие искры-частицы,
## ускоряющиеся на высоких частотах. Двойной тап — вспышка и смена палитры.

const LAYER_COUNT := 3
const PALETTES := [
	[Color(0.2, 0.6, 1.0), Color(0.2, 1.5, 3.0)],
	[Color(1.0, 0.3, 0.6), Color(3.0, 0.4, 1.2)],
	[Color(0.3, 1.0, 0.7), Color(0.4, 3.0, 1.5)],
]

var _materials: Array[ShaderMaterial] = []
var _base_speeds: Array[float] = []
var _particles: GPUParticles3D
var _process_material: ParticleProcessMaterial
var _palette_index := 0
var speed_scale := 1.0


func _ready() -> void:
	for i in LAYER_COUNT:
		var mesh := PlaneMesh.new()
		mesh.orientation = PlaneMesh.FACE_Z
		mesh.size = Vector2(4.0, 1.2)
		mesh.subdivide_width = 64
		mesh.subdivide_depth = 32
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/silk_wave.gdshader")
		mat.set_shader_parameter("layer_offset", i * 2.1)
		_base_speeds.append(1.0 + i * 0.25)
		mat.set_shader_parameter("layer_speed", _base_speeds[i])
		_materials.append(mat)
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.mesh = mesh
		mesh_instance.material_override = mat
		mesh_instance.position = Vector3(0.0, (i - 1) * 0.35, (i - 1) * 0.4)
		add_child(mesh_instance)
	_build_sparks()
	_apply_palette()


func _build_sparks() -> void:
	_process_material = ParticleProcessMaterial.new()
	_process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_process_material.emission_box_extents = Vector3(2.0, 0.6, 0.5)
	_process_material.direction = Vector3(0.0, 1.0, 0.0)
	_process_material.spread = 180.0
	_process_material.gravity = Vector3(0.0, 0.2, 0.0)
	_process_material.initial_velocity_min = 0.2
	_process_material.initial_velocity_max = 0.6
	_process_material.scale_min = 0.02
	_process_material.scale_max = 0.06
	_process_material.color = Color(0.4, 0.8, 3.0)
	_particles = GPUParticles3D.new()
	_particles.process_material = _process_material
	_particles.amount = 64
	_particles.lifetime = 3.0
	add_child(_particles)


func _process(_delta: float) -> void:
	for i in _materials.size():
		_materials[i].set_shader_parameter("layer_speed", _base_speeds[i] * speed_scale)
		AudioAnalyzer.push_to_material(_materials[i])
	if _process_material != null:
		var boost := AudioAnalyzer.highs
		_process_material.initial_velocity_min = 0.2 + boost * 1.5
		_process_material.initial_velocity_max = 0.6 + boost * 3.0


func _apply_palette() -> void:
	var palette: Array = PALETTES[_palette_index]
	for mat in _materials:
		mat.set_shader_parameter("palette_a", palette[0])
		mat.set_shader_parameter("palette_b", palette[1])


func cycle_palette() -> void:
	_palette_index = (_palette_index + 1) % PALETTES.size()
	_apply_palette()


func flash() -> void:
	cycle_palette()
	if _particles != null:
		_particles.restart()
