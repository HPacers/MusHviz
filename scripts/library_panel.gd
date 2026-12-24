extends PanelContainer
## Выдвижная панель библиотеки Яндекс Музыки: токен (с маскированием), поиск,
## «Мне нравится» и плейлисты. Крупные тач-элементы, отступы от краёв экрана.

signal track_selected(track: Dictionary)
signal tracks_loaded(tracks: Array)
signal close_requested

const UiTheme = preload("res://scripts/ui_theme.gd")

var client: Node

var _token_edit: LineEdit
var _search_edit: LineEdit
var _source_option: OptionButton
var _list: VBoxContainer
var _status: Label


func _ready() -> void:
	# Полупрозрачная панель с отступами, а не полноэкранная заливка.
	offset_left = 24
	offset_top = 24
	offset_right = -24
	offset_bottom = -24

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)
	var title := Label.new()
	title.text = "Яндекс Музыка"
	title.add_theme_font_size_override("font_size", 38)
	header.add_child(title)
	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)
	var close_btn := _make_button("Закрыть")
	close_btn.pressed.connect(func(): close_requested.emit())
	header.add_child(close_btn)

	var token_row := HBoxContainer.new()
	vbox.add_child(token_row)
	_token_edit = LineEdit.new()
	_token_edit.secret = true
	_token_edit.placeholder_text = "OAuth-токен"
	_token_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_token_edit.custom_minimum_size = Vector2(0, UiTheme.CONTROL_HEIGHT)
	if client != null:
		_token_edit.text = client.token
	token_row.add_child(_token_edit)
	var save_btn := _make_button("Сохранить")
	save_btn.pressed.connect(_on_save_token)
	token_row.add_child(save_btn)

	var search_row := HBoxContainer.new()
	vbox.add_child(search_row)
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Поиск треков"
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.custom_minimum_size = Vector2(0, UiTheme.CONTROL_HEIGHT)
	_search_edit.text_submitted.connect(func(_t): _on_source_changed(2))
	search_row.add_child(_search_edit)
	var search_btn := _make_button("Поиск")
	search_btn.pressed.connect(_on_search_pressed)
	search_row.add_child(search_btn)

	_source_option = OptionButton.new()
	_source_option.add_item("Мне нравится")
	_source_option.add_item("Плейлисты")
	_source_option.add_item("Результаты поиска")
	_source_option.custom_minimum_size = Vector2(0, UiTheme.CONTROL_HEIGHT)
	_source_option.item_selected.connect(_on_source_changed)
	vbox.add_child(_source_option)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)


func _make_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, UiTheme.BUTTON_HEIGHT)
	return b


func _on_save_token() -> void:
	var clean: String = client.sanitize_token(_token_edit.text)
	if clean == "":
		_status.text = "Вставьте OAuth-токен"
		return
	_status.text = "Проверка токена..."
	var ok: bool = await client.validate_token(clean)
	if not ok:
		_status.text = client.last_error
		return
	client.save_token(clean)
	_token_edit.text = clean
	if OS.get_name() == "Android":
		# FileAccessAndroid не умеет писать в user://, токен живёт только в памяти.
		_status.text = "Токен работает в этой сессии. Godot на Android не сохраняет user:// между перезапусками."
	else:
		_status.text = "Токен сохранён и работает"
	refresh()


func _on_search_pressed() -> void:
	_source_option.select(2)
	_on_source_changed(2)


func _on_source_changed(index: int) -> void:
	match index:
		0:
			await load_likes()
		1:
			await load_playlists()
		2:
			await run_search()


func refresh() -> void:
	await _on_source_changed(_source_option.selected)


func load_likes() -> void:
	_set_loading("Загрузка «Мне нравится»...")
	var tracks: Array = await client.fetch_likes()
	_finish_load(tracks, "Нет любимых треков")


func load_playlists() -> void:
	_set_loading("Загрузка плейлистов...")
	var playlists: Array = await client.fetch_playlists()
	if client.last_error != "":
		_status.text = client.last_error
		return
	_clear_list()
	if playlists.is_empty():
		_status.text = "Нет плейлистов"
		return
	for p in playlists:
		var b := _make_button("%s (%d)" % [p["title"], p["count"]])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.pressed.connect(func(): _open_playlist(p["uuid"]))
		_list.add_child(b)
	_status.text = "Плейлистов: %d" % playlists.size()


func _open_playlist(uuid: String) -> void:
	_set_loading("Загрузка плейлиста...")
	var tracks: Array = await client.fetch_playlist_tracks(uuid)
	_finish_load(tracks, "Плейлист пуст")


func run_search() -> void:
	var query := _search_edit.text.strip_edges()
	if query == "":
		_status.text = "Введите поисковый запрос"
		return
	_set_loading("Поиск...")
	var tracks: Array = await client.search(query)
	_finish_load(tracks, "Ничего не найдено")


func _set_loading(text: String) -> void:
	_status.text = text
	_clear_list()


func _finish_load(tracks: Array, empty_text: String) -> void:
	if client.last_error != "":
		_status.text = client.last_error
		return
	tracks_loaded.emit(tracks)
	_clear_list()
	if tracks.is_empty():
		_status.text = empty_text
		return
	for track in tracks:
		_add_track_button(track)
	_status.text = "Треков: %d" % tracks.size()


func _add_track_button(track: Dictionary) -> void:
	var b := _make_button("%s — %s" % [track["title"], track["artist"]])
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.pressed.connect(func(): track_selected.emit(track))
	_list.add_child(b)


func _clear_list() -> void:
	for child in _list.get_children():
		child.queue_free()
