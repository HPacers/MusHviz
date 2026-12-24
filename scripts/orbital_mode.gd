extends Node3D
## Orbital / Gaia (PS3 Earth): сфера с процедурной атмосферой (Fresnel),
## «огородними огнями» и energy-сеткой, 4 вращающихся спектральных кольца
## (интенсивность каждого кольца следует своей полосе) на звёздном небе.

const PLANET_SHADER = preload("res://shaders/orbital_planet.gdshader")
const SKY_SHADER = preload("res://shaders/starfield.gdshader")

const RING_COLORS := [
	Color(0.2, 0.4, 1.0),
	Color(0.2, 1.5, 3.0),
	Color(1.5, 0.4, 3.0),
	Color(3.0, 0.4, 1.2),
]

var _env: Environment
var _sky: Sky
var _sky_mat: ShaderMaterial
var _planet: MeshInstance3D
var _planet_mat: ShaderMaterial
var _rings: Array[MeshInstance3D] = []
var _ring_mats: Array[StandardMaterial3D] = []
var _flash := 0.0
var _active := false
var spin_scale := 1.0


func setup(env: Environment) -> void:
	_env = env
	_build_sky()
	_build_planet()
	_build_rings()
	set_active(false)


func _build_sky() -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY_SHADER
	_sky = Sky.new()
	_sky.sky_material = _sky_mat


func _build_planet() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 64
	sphere.rings = 32
	_planet_mat = ShaderMaterial.new()
	_planet_mat.shader = PLANET_SHADER
	_planet = MeshInstance3D.new()
	_planet.mesh = sphere
	_planet.material_override = _planet_mat
	add_child(_planet)


func _build_rings() -> void:
	for i in 4:
		var torus := TorusMesh.new()
		torus.inner_radius = 1.4 + i * 0.18
		torus.outer_radius = 1.43 + i * 0.18
		torus.rings = 64
		torus.ring_segments = 8
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = RING_COLORS[i]
		mat.emission_enabled = true
		mat.emission = RING_COLORS[i]
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.mesh = torus
		mesh_instance.material_override = mat
		mesh_instance.rotation.x = 0.4 + i * 0.05
		add_child(mesh_instance)
		_rings.append(mesh_instance)
		_ring_mats.append(mat)


func set_active(value: bool) -> void:
	_active = value
	visible = value
	set_process(value)
	if _env != null:
		if value:
			_env.background_mode = Environment.BG_SKY
			_env.sky = _sky
		else:
			_env.background_mode = Environment.BG_COLOR
			_env.sky = null


func flash() -> void:
	_flash = 1.0


func _process(delta: float) -> void:
	if not _active:
		return
	_flash = move_toward(_flash, 0.0, delta * 1.5)
	_planet_mat.set_shader_parameter("flash", _flash)
	AudioAnalyzer.push_to_material(_planet_mat)
	AudioAnalyzer.push_to_material(_sky_mat)
	_planet.rotation.y += delta * 0.05 * spin_scale
	var bands := [
		AudioAnalyzer.sub_bass,
		AudioAnalyzer.bass,
		AudioAnalyzer.mids,
		AudioAnalyzer.highs,
	]
	for i in _rings.size():
		_rings[i].rotation.y += delta * (0.2 + i * 0.1) * spin_scale
		_ring_mats[i].emission = RING_COLORS[i] * (0.3 + bands[i] * 2.0)
