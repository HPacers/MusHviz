extends Node3D
## MusHviz — Этап 3.
## Сцена собирается кодом: WorldEnvironment (ACES + HDR Glow), Kamera-rig,
## PS3 Silk Waves, плееры Music/Mic, Yandex client, библиотека и HUD.
## Тач: тап — HUD, свайп — камера, pinch — bloom, двойной тап — вспышка+палитра.

const AudioFileLoader = preload("res://scripts/audio_file_loader.gd")
const YandexMusicClient = preload("res://scripts/yandex_music_client.gd")
const LibraryPanel = preload("res://scripts/library_panel.gd")
const SilkWaves = preload("res://scripts/silk_waves.gd")
const NeonMode = preload("res://scripts/neon_mode.gd")
const OrbitalMode = preload("res://scripts/orbital_mode.gd")
const UiTheme = preload("res://scripts/ui_theme.gd")

var music_player: AudioStreamPlayer
var mic_player: AudioStreamPlayer
var play_pause_button: Button
var track_label: Label
var artist_label: Label
var status_label: Label
var cover_rect: TextureRect
var file_dialog: FileDialog
var hud_root: Control
var library_panel: PanelContainer
var _drawer: Control
var _drawer_open := true
var menu_button: Button

var yandex: Node
var silk: Node3D
var neon: Node3D
var orbital: Node3D
var _env: Environment
var _camera: Camera3D
var _camera_rig: Node3D
var _mode := 0 # 0 = Silk Waves, 1 = Neon, 2 = Orbital
var mode_option: OptionButton

var _queue: Array = []
var _queue_index := -1
var _yandex_active := false
var _stream_cache := {}
var _preloading := false

# Жесты и автоскрытие HUD
var _touches := {}
var _touch_start := {}
var _touch_time := {}
var _drag_distance := 0.0
var _last_pinch_dist := 0.0
var _last_tap_msec := 0
var _last_input_msec := 0


func _ready() -> void:
	DisplayServer.screen_set_keep_on(true)
	Engine.max_fps = 60 # ограничение FPS для мобильного CPU/GPU и нагрева
	_last_input_msec = Time.get_ticks_msec()
	yandex = YandexMusicClient.new()
	add_child(yandex)
	yandex.authorization_failed.connect(_on_auth_failed)
	_build_world()
	_build_audio()
	_build_hud()
	get_viewport().size_changed.connect(_on_viewport_resized)
	_apply_safe_area()
	neon.resize(get_viewport().get_visible_rect().size)
	_request_audio_permissions()


func _build_world() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.005, 0.008, 0.02)
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.glow_enabled = true
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_env.glow_hdr_threshold = 0.9
	_env.glow_hdr_scale = 2.0
	_env.glow_bloom = 0.05
	_env.set_glow_level(0, false)
	_env.set_glow_level(1, true)
	_env.set_glow_level(2, true)
	_env.set_glow_level(3, true)
	_env.set_glow_level(4, false)
	_env.set_glow_level(5, false)
	_env.set_glow_level(6, false)
	var world_env := WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	_camera_rig = Node3D.new()
	add_child(_camera_rig)
	_camera = Camera3D.new()
	_camera.position = Vector3(0.0, 0.0, 3.0)
	_camera.current = true
	_camera_rig.add_child(_camera)

	silk = SilkWaves.new()
	add_child(silk)

	neon = NeonMode.new()
	add_child(neon)
	neon.setup(_camera)

	orbital = OrbitalMode.new()
	add_child(orbital)
	orbital.setup(_env)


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
	hud_root.theme = UiTheme.build()
	layer.add_child(hud_root)

	# HUD — выдвижная панель: при закрытии уезжает вниз, кнопка «Меню» остаётся.
	_drawer = Control.new()
	_drawer.name = "Drawer"
	_drawer.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.add_child(_drawer)

	var margin := MarginContainer.new()
	margin.name = "SafeArea"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drawer.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	# Верхняя панель: бренд и выбор визуального пресета.
	var top := HBoxContainer.new()
	vbox.add_child(top)
	var brand := Label.new()
	brand.text = "MusHviz"
	brand.add_theme_font_size_override("font_size", 38)
	top.add_child(brand)
	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(top_spacer)
	mode_option = OptionButton.new()
	mode_option.add_item("Silk Waves")
	mode_option.add_item("Neon")
	mode_option.add_item("Orbital")
	mode_option.custom_minimum_size = Vector2(0, UiTheme.CONTROL_HEIGHT)
	mode_option.item_selected.connect(_on_mode_selected)
	top.add_child(mode_option)

	# Кнопки источников звука — крупные, под палец.
	var sources := HBoxContainer.new()
	sources.add_theme_constant_override("separation", 12)
	vbox.add_child(sources)
	sources.add_child(_make_button("Яндекс", _on_yandex_pressed))
	sources.add_child(_make_button("Файлы", _on_files_pressed))
	sources.add_child(_make_button("Микрофон", _on_mic_pressed))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(status_label)

	# Нижняя панель плеера: обложка, название/исполнитель, Play/Pause.
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	vbox.add_child(bottom)
	cover_rect = TextureRect.new()
	cover_rect.custom_minimum_size = Vector2(96, 96)
	cover_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bottom.add_child(cover_rect)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(titles)
	track_label = Label.new()
	track_label.text = "MusHviz"
	track_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titles.add_child(track_label)
	artist_label = Label.new()
	artist_label.text = ""
	artist_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titles.add_child(artist_label)
	play_pause_button = _make_button("Play", _on_play_pause)
	play_pause_button.custom_minimum_size = Vector2(150, UiTheme.BUTTON_HEIGHT)
	bottom.add_child(play_pause_button)

	library_panel = LibraryPanel.new()
	library_panel.client = yandex
	library_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	library_panel.visible = false
	library_panel.close_requested.connect(_on_library_close)
	library_panel.track_selected.connect(_on_yandex_track_selected)
	library_panel.tracks_loaded.connect(_on_tracks_loaded)
	hud_root.add_child(library_panel)

	# Кнопка-ручка всегда видна, даже когда HUD задвинут.
	menu_button = Button.new()
	menu_button.text = "Меню"
	menu_button.custom_minimum_size = Vector2(0, UiTheme.BUTTON_HEIGHT)
	menu_button.pressed.connect(_toggle_drawer)
	hud_root.add_child(menu_button)
	_layout_menu_button.call_deferred()

	file_dialog = FileDialog.new()
	file_dialog.use_native_dialog = false
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.filters = PackedStringArray(["*.mp3, *.ogg, *.wav ; Audio files"])
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.title = "Открыть аудиофайл"
	file_dialog.size = Vector2i(900, 600)
	if OS.get_name() == "Android" and DirAccess.dir_exists_absolute("/storage/emulated/0"):
		file_dialog.current_dir = "/storage/emulated/0"
	file_dialog.files_selected.connect(_on_files_selected)
	add_child(file_dialog)


func _make_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, UiTheme.BUTTON_HEIGHT)
	if action.is_valid():
		b.pressed.connect(action)
	return b


func _apply_safe_area() -> void:
	if not is_instance_valid(hud_root):
		return
	var logical := get_viewport().get_visible_rect().size
	var physical := Vector2(DisplayServer.window_get_size())
	var sx := 1.0
	var sy := 1.0
	if logical.x > 0.0 and logical.y > 0.0 and physical.x > 0.0 and physical.y > 0.0:
		# Safe Area возвращается в физических пикселях, а Control — в логических
		# (при stretch canvas_items они отличаются).
		sx = physical.x / logical.x
		sy = physical.y / logical.y
	var area := DisplayServer.get_display_safe_area()
	var area_pos := Vector2(area.position.x / sx, area.position.y / sy)
	var area_end := Vector2(area.end.x / sx, area.end.y / sy)
	var margin := hud_root.get_node("Drawer/SafeArea") as MarginContainer
	margin.add_theme_constant_override("margin_left", int(area_pos.x) + 16)
	margin.add_theme_constant_override("margin_top", int(area_pos.y) + 16)
	margin.add_theme_constant_override("margin_right", int(logical.x - area_end.x) + 16)
	margin.add_theme_constant_override("margin_bottom", int(logical.y - area_end.y) + 16)


func _process(_delta: float) -> void:
	_read_gamepad()


func _read_gamepad() -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return
	var dev: int = pads[0]
	var lx := Input.get_joy_axis(dev, JOY_AXIS_LEFT_X)
	var ly := Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y)
	if absf(lx) > 0.2:
		_camera_rig.rotation.y -= lx * 0.03
	if absf(ly) > 0.2:
		_camera_rig.rotation.x = clampf(_camera_rig.rotation.x - ly * 0.03, -0.6, 0.6)
	var rt := Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT)
	var lt := Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT)
	if rt > 0.01:
		_env.glow_intensity = clampf(0.5 + rt * 2.0, 0.1, 3.0)
	if lt > 0.01:
		if _mode == 0:
			silk.speed_scale = 1.0 + lt * 2.0
		elif _mode == 2:
			orbital.spin_scale = 1.0 + lt * 2.0


func _on_mode_selected(index: int) -> void:
	_mode = index
	silk.visible = _mode == 0
	neon.set_active(_mode == 1)
	orbital.set_active(_mode == 2)


func _on_library_close() -> void:
	library_panel.visible = false


func _on_viewport_resized() -> void:
	_apply_safe_area()
	_layout_menu_button()
	neon.resize(get_viewport().get_visible_rect().size)
	if not _drawer_open:
		_drawer.position.y = get_viewport().get_visible_rect().size.y


func _layout_menu_button() -> void:
	if not is_instance_valid(menu_button):
		return
	var logical := get_viewport().get_visible_rect().size
	menu_button.position = Vector2(logical.x - menu_button.size.x - 12.0, (logical.y - menu_button.size.y) * 0.5)


func _toggle_drawer() -> void:
	_drawer_open = not _drawer_open
	var target_y := 0.0
	if not _drawer_open:
		target_y = get_viewport().get_visible_rect().size.y
	var tween := create_tween()
	tween.tween_property(_drawer, "position:y", target_y, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _unhandled_input(event: InputEvent) -> void:
	_last_input_msec = Time.get_ticks_msec()
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A:
		_flash_current_mode()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			_touch_start[event.index] = event.position
			_touch_time[event.index] = Time.get_ticks_msec()
			_drag_distance = 0.0
			if _touches.size() == 2:
				_last_pinch_dist = _pinch_distance()
		else:
			var started_time: int = _touch_time.get(event.index, 0)
			_touches.erase(event.index)
			_touch_start.erase(event.index)
			_touch_time.erase(event.index)
			if (_drag_distance < 24.0 and Time.get_ticks_msec() - started_time < 350
					and _touches.is_empty()):
				_on_tap()
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		_drag_distance += event.relative.length()
		if _touches.size() == 1:
			_camera_rig.rotation.y -= event.relative.x * 0.005
			_camera_rig.rotation.x = clampf(
				_camera_rig.rotation.x - event.relative.y * 0.005, -0.6, 0.6)
			if _mode == 1:
				neon.add_swirl(event.relative.x * 0.0008)
		elif _touches.size() == 2:
			var dist := _pinch_distance()
			if _last_pinch_dist > 0.0 and dist > 0.0:
				_env.glow_intensity = clampf(
					_env.glow_intensity * (dist / _last_pinch_dist), 0.1, 3.0)
			_last_pinch_dist = dist


func _pinch_distance() -> float:
	var points := _touches.values()
	if points.size() < 2:
		return 0.0
	return (points[0] as Vector2).distance_to(points[1] as Vector2)


func _on_tap() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_tap_msec < 300:
		# Двойной тап: вспышка частиц + смена палитры; отмена отложенного одиночного тапа.
		_last_tap_msec = 0
		_flash_current_mode()
		return
	_last_tap_msec = now
	# Небольшая пауза, чтобы отличить одиночный тап от двойного.
	await get_tree().create_timer(0.3).timeout
	if _last_tap_msec == now:
		_toggle_drawer()


func _flash_current_mode() -> void:
	match _mode:
		0:
			silk.flash()
		1:
			neon.flash()
		2:
			orbital.flash()


func _request_audio_permissions() -> void:
	if OS.get_name() != "Android":
		return
	OS.request_permissions()


func _has_permission(permission: String) -> bool:
	if OS.get_name() != "Android":
		return true
	# Android-only API, поэтому вызываем динамически, чтобы скрипт
	# компилировался и на десктопных сборках движка.
	if not OS.has_method("get_granted_permissions"):
		return false
	var granted: PackedStringArray = OS.call("get_granted_permissions")
	return granted.has(permission)


func _mic_permission_granted() -> bool:
	return _has_permission("android.permission.RECORD_AUDIO")


func _on_yandex_pressed() -> void:
	library_panel.visible = not library_panel.visible
	if library_panel.visible and yandex.is_authorized():
		library_panel.refresh()


func _on_auth_failed() -> void:
	status_label.text = "Токен Яндекс недействителен или истёк — проверьте поле токена"


func _on_tracks_loaded(tracks: Array) -> void:
	_queue = tracks
	_queue_index = -1


func _on_yandex_track_selected(track: Dictionary) -> void:
	_queue_index = _queue.find(track)
	await _play_yandex_track(track)
	_preload_neighbor()


func _play_yandex_track(track: Dictionary) -> void:
	_yandex_active = true
	status_label.text = "Загрузка: " + track["title"]
	var stream: AudioStreamMP3 = _stream_cache.get(track["id"])
	if stream == null:
		stream = await yandex.download_track(track["id"])
	if stream == null:
		status_label.text = "Недоступен: " + yandex.last_error
		return
	mic_player.stop()
	music_player.stream = stream
	music_player.play()
	AudioAnalyzer.set_source(AudioAnalyzer.SOURCE_MUSIC)
	track_label.text = track["title"]
	artist_label.text = track["artist"]
	play_pause_button.text = "Pause"
	status_label.text = ""
	_load_cover(track["cover"])


func _load_cover(cover_url: String) -> void:
	if cover_url == "":
		cover_rect.texture = null
		return
	var texture: Texture2D = await yandex.load_cover_texture(cover_url)
	if texture != null:
		cover_rect.texture = texture


## Предзагрузка следующего трека в очереди, чтобы не было пауз.
func _preload_neighbor() -> void:
	if _preloading or not _yandex_active or _queue_index + 1 >= _queue.size():
		return
	var next_track: Dictionary = _queue[_queue_index + 1]
	if _stream_cache.has(next_track["id"]):
		return
	_preloading = true
	var stream: AudioStreamMP3 = await yandex.download_track(next_track["id"])
	_preloading = false
	if stream != null:
		_stream_cache[next_track["id"]] = stream


func _on_files_pressed() -> void:
	if OS.get_name() == "Android":
		# FileAccessAndroid в Godot 4.3 читает только ассеты из APK,
		# внешние файлы телефона через FileAccess прочитать нельзя.
		status_label.text = "На Android Godot 4.3 не читает внешние аудиофайлы (только ассеты из APK). Используйте «Яндекс» или «Микрофон»."
		return
	if (not _has_permission("android.permission.READ_MEDIA_AUDIO")
			and not _has_permission("android.permission.READ_EXTERNAL_STORAGE")):
		_request_audio_permissions()
		status_label.text = "Разрешите доступ к медиа, затем нажмите «Файлы» снова"
		return
	if OS.get_name() == "Android" and DirAccess.dir_exists_absolute("/storage/emulated/0"):
		file_dialog.current_dir = "/storage/emulated/0"
	file_dialog.popup_centered()


func _on_files_selected(paths: PackedStringArray) -> void:
	if paths.is_empty():
		return
	var stream := AudioFileLoader.load_audio(paths[0])
	if stream == null:
		status_label.text = "Не удалось загрузить: " + paths[0].get_file()
		return
	_yandex_active = false
	mic_player.stop()
	music_player.stream = stream
	music_player.play()
	AudioAnalyzer.set_source(AudioAnalyzer.SOURCE_MUSIC)
	track_label.text = paths[0].get_file()
	artist_label.text = "Локальный файл"
	play_pause_button.text = "Pause"
	status_label.text = ""


func _on_mic_pressed() -> void:
	if not _mic_permission_granted():
		_request_audio_permissions()
		status_label.text = "Разрешите микрофон, затем нажмите «Микрофон» снова"
		return
	_yandex_active = false
	music_player.stop()
	if not mic_player.playing:
		mic_player.play()
	AudioAnalyzer.set_source(AudioAnalyzer.SOURCE_MIC)
	track_label.text = "Живой вход с микрофона"
	artist_label.text = "Тихо для динамиков"
	play_pause_button.text = "Pause"
	status_label.text = ""


func _on_play_pause() -> void:
	var active := mic_player if AudioAnalyzer.source == AudioAnalyzer.SOURCE_MIC else music_player
	if not active.playing and active.stream == null:
		status_label.text = "Сначала выберите трек или источник звука"
		return
	if active.playing and not active.stream_paused:
		active.stream_paused = true
		play_pause_button.text = "Play"
	else:
		if not active.playing:
			active.play()
		active.stream_paused = false
		play_pause_button.text = "Pause"


func _on_track_finished() -> void:
	if _yandex_active and _queue_index + 1 < _queue.size():
		_queue_index += 1
		await _play_yandex_track(_queue[_queue_index])
		_preload_neighbor()
	else:
		play_pause_button.text = "Play"
		AudioAnalyzer.set_source(AudioAnalyzer.SOURCE_NONE)
