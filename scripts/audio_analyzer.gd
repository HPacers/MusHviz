extends Node
## AudioAnalyzer (autoload).
## Читает AudioEffectSpectrumAnalyzerInstance с шин "Music" и "Mic"
## (Godot 4: magnitude читаются с instance через AudioServer.get_bus_effect_instance),
## сглаживает значения (быстрая атака / плавный спад) и детектирует бит.
## Значения публикуются в публичные поля и отправляются в uniform'ы материалов
## шейдеров через push_to_material() (глобальные шейдерные параметры в рантайме
## в этой сборке Godot не регистрируются, поэтому используются обычные uniform'ы).

const SOURCE_NONE := "none"
const SOURCE_MUSIC := "music"
const SOURCE_MIC := "mic"

const BAND_RANGES := {
	"sub_bass": Vector2(20.0, 60.0),
	"bass": Vector2(60.0, 250.0),
	"mids": Vector2(250.0, 2000.0),
	"highs": Vector2(2000.0, 16000.0),
}
const FULL_RANGE := Vector2(20.0, 16000.0)

const ATTACK := 0.45
const RELEASE := 0.06
const BEAT_COOLDOWN := 0.18
const BEAT_RATIO := 1.4
const BEAT_MIN_ENERGY := 0.2
const BEAT_DECAY := 4.0

var source: String = SOURCE_NONE

var sub_bass := 0.0
var bass := 0.0
var mids := 0.0
var highs := 0.0
var energy := 0.0
var beat := 0.0

var _smooth := {}
var _avg_energy := 0.0
var _since_beat := 10.0
var _points := {} # source -> Vector2i(bus_idx, effect_idx)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_points[SOURCE_MUSIC] = _find_analyzer("Music")
	_points[SOURCE_MIC] = _find_analyzer("Mic")
	for band in BAND_RANGES:
		_smooth[band] = 0.0
	_smooth["energy"] = 0.0


## Отправляет актуальные значения анализатора в uniform'ы shader-материала.
func push_to_material(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("sub_bass", sub_bass)
	mat.set_shader_parameter("bass", bass)
	mat.set_shader_parameter("mids", mids)
	mat.set_shader_parameter("highs", highs)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("beat", beat)


func _find_analyzer(bus_name: String) -> Vector2i:
	var bus_idx := AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		push_warning("MusHviz: audio bus not found: " + bus_name)
		return Vector2i(-1, -1)
	for i in AudioServer.get_bus_effect_count(bus_idx):
		if AudioServer.get_bus_effect(bus_idx, i) is AudioEffectSpectrumAnalyzer:
			return Vector2i(bus_idx, i)
	push_warning("MusHviz: no AudioEffectSpectrumAnalyzer on bus " + bus_name)
	return Vector2i(-1, -1)


func set_source(new_source: String) -> void:
	source = new_source
	_since_beat = 10.0


func _process(delta: float) -> void:
	beat = maxf(beat - delta * BEAT_DECAY, 0.0)
	_since_beat += delta
	var analyzer := _active_instance()
	if analyzer == null:
		for band in _smooth:
			_smooth[band] = move_toward(_smooth[band], 0.0, delta)
		_publish()
		return
	for band in BAND_RANGES:
		var freq_range: Vector2 = BAND_RANGES[band]
		var target := _magnitude(analyzer, freq_range)
		_smooth[band] = _smooth_value(_smooth[band], target)
	var target_energy := _magnitude(analyzer, FULL_RANGE)
	_smooth["energy"] = _smooth_value(_smooth["energy"], target_energy)
	_avg_energy = lerp(_avg_energy, _smooth["energy"], 0.02)
	_detect_beat()
	_publish()


func _active_instance() -> AudioEffectSpectrumAnalyzerInstance:
	if not _points.has(source):
		return null
	var point: Vector2i = _points[source]
	if point.x < 0:
		return null
	return AudioServer.get_bus_effect_instance(point.x, point.y) as AudioEffectSpectrumAnalyzerInstance


func _magnitude(analyzer: AudioEffectSpectrumAnalyzerInstance, freq_range: Vector2) -> float:
	var v := analyzer.get_magnitude_for_frequency_range(
		freq_range.x, freq_range.y, AudioEffectSpectrumAnalyzerInstance.MAGNITUDE_AVERAGE)
	return clampf((v.x + v.y) * 0.5, 0.0, 1.0)


func _smooth_value(current: float, target: float) -> float:
	return lerp(current, target, ATTACK if target > current else RELEASE)


func _detect_beat() -> void:
	if _since_beat < BEAT_COOLDOWN:
		return
	if _smooth["energy"] > BEAT_MIN_ENERGY and _smooth["energy"] > _avg_energy * BEAT_RATIO + 0.05:
		beat = 1.0
		_since_beat = 0.0


func _publish() -> void:
	sub_bass = _smooth["sub_bass"]
	bass = _smooth["bass"]
	mids = _smooth["mids"]
	highs = _smooth["highs"]
	energy = _smooth["energy"]
