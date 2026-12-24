extends Node3D
## MusHviz — Этап 1.
## Вся сцена собирается кодом (в .tscn только корневой узел):
## WorldEnvironment (ACES + HDR Glow), камера, тестовые HDR-столбцы,
## плееры Music/Mic и минимальный тач-HUD с Safe Area.

const AudioFileLoader = preload("res://scripts/audio_file_loader.gd")

var music_player: AudioStreamPlayer
var mic_player: AudioStreamPlayer
var play_pause_button: Button
var track_label: Label
var file_dialog: FileDialog
var hud_root: Control


func _ready() -> void:
	DisplayServer.screen_set_keep_on(true)
	_build_world()
	_build_audio()
	_build_hud()
	get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()
	_request_audio_permissions()


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.005, 0.008, 0.02)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 0.9
	env.glow_hdr_scale = 2.0
	env.glow_bloom = 0.05
	env.set_glow_level(0, false)
	env.set_glow_level(1, true)
	env.set_glow_level(2, true)
	env.set_glow_level(3, true)
	env.set_glow_level(4, false)
	env.set_glow_level(5, false)
	env.set_glow_level(6, false)
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 0.0, 3.0)
	add_child(camera)

	var quad := QuadMesh.new()
	quad.size = Vector2(2.4, 1.4)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/bands_debug.gdshader")
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = quad
	mesh_instance.material_override = mat
	add_child(mesh_instance)


func _build_audio() -> void:
	music_player = AudioStreamPlayer.new()
	music_player.bus = "Music"
	add_child(music_player)
	music_player.finished.connect(_on_track_finished)

	mic_player = AudioStreamPlayer.new()
	mic_player.bus = "Mic"
	mic_player.stream = AudioStreamMicrophone.new()
	add_child(mic_player)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(hud_root)

	var margin := MarginContainer.new()
	margin.name = "SafeArea"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.add_child(margin)

	var vbox := VBoxContainer.new()
	margin.add_child(vbox)

	var top := HBoxContainer.new()
	vbox.add_child(top)
	top.add_child(_make_button("Files", _on_files_pressed))
	top.add_child(_make_button("Mic", _on_mic_pressed))
	var yandex := _make_button("Yandex (Stage 2)", Callable())
	yandex.disabled = true
	top.add_child(yandex)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var bottom := HBoxContainer.new()
	vbox.add_child(bottom)
	play_pause_button = _make_button("Play", _on_play_pause)
	bottom.add_child(play_pause_button)
	track_label = Label.new()
	track_label.text = "MusHviz — Stage 1"
	bottom.add_child(track_label)

	file_dialog = FileDialog.new()
	file_dialog.use_native_dialog = true
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.filters = PackedStringArray(["*.mp3, *.ogg, *.wav ; Audio files"])
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.title = "Open audio file"
	file_dialog.size = Vector2i(900, 600)
	file_dialog.files_selected.connect(_on_files_selected)
	add_child(file_dialog)


func _make_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 56)
	if action.is_valid():
		b.pressed.connect(action)
	return b


func _apply_safe_area() -> void:
	if not is_instance_valid(hud_root):
		return
	var area := DisplayServer.get_display_safe_area()
	var viewport_size := get_viewport().get_visible_rect().size
	var margin := hud_root.get_node("SafeArea") as MarginContainer
	margin.add_theme_constant_override("margin_left", area.position.x)
	margin.add_theme_constant_override("margin_top", area.position.y)
	margin.add_theme_constant_override("margin_right", int(viewport_size.x) - area.end.x)
	margin.add_theme_constant_override("margin_bottom", int(viewport_size.y) - area.end.y)


func _request_audio_permissions() -> void:
	if OS.get_name() != "Android":
		return
	OS.request_permissions()


func _mic_permission_granted() -> bool:
	if OS.get_name() != "Android":
		return true
	# Android-only API, поэтому вызываем динамически, чтобы скрипт
	# компилировался и на десктопных сборках движка.
	if not OS.has_method("get_granted_permissions"):
		return false
	var granted: PackedStringArray = OS.call("get_granted_permissions")
	return granted.has("android.permission.RECORD_AUDIO")


func _on_files_pressed() -> void:
	file_dialog.popup_centered()


func _on_files_selected(paths: PackedStringArray) -> void:
	if paths.is_empty():
		return
	var stream := AudioFileLoader.load_audio(paths[0])
	if stream == null:
		track_label.text = "Cannot load: " + paths[0].get_file()
		return
	mic_player.stop()
	music_player.stream = stream
	music_player.play()
	AudioAnalyzer.set_source(AudioAnalyzer.SOURCE_MUSIC)
	track_label.text = paths[0].get_file()
	play_pause_button.text = "Pause"


func _on_mic_pressed() -> void:
	if not _mic_permission_granted():
		_request_audio_permissions()
		track_label.text = "Grant RECORD_AUDIO, then tap Mic again"
		return
	music_player.stop()
	if not mic_player.playing:
		mic_player.play()
	AudioAnalyzer.set_source(AudioAnalyzer.SOURCE_MIC)
	track_label.text = "Live mic input (silent to speakers)"
	play_pause_button.text = "Pause"


func _on_play_pause() -> void:
	var active := mic_player if AudioAnalyzer.source == AudioAnalyzer.SOURCE_MIC else music_player
	if active.playing and not active.stream_paused:
		active.stream_paused = true
		play_pause_button.text = "Play"
	else:
		if not active.playing:
			active.play()
		active.stream_paused = false
		play_pause_button.text = "Pause"


func _on_track_finished() -> void:
	play_pause_button.text = "Play"
	AudioAnalyzer.set_source(AudioAnalyzer.SOURCE_NONE)
