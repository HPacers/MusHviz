extends PanelContainer
## Библиотека Яндекс Музыки: токен (с маскированием), поиск,
## «Мне нравится» и пользовательские плейлисты.

signal track_selected(track: Dictionary)
signal tracks_loaded(tracks: Array)

var client: Node

var _token_edit: LineEdit
var _search_edit: LineEdit
var _source_option: OptionButton
var _list: VBoxContainer
var _status: Label


func _ready() -> void:
	var vbox := VBoxContainer.new()
	add_child(vbox)

	var token_row := HBoxContainer.new()
	vbox.add_child(token_row)
	_token_edit = LineEdit.new()
	_token_edit.secret = true
	_token_edit.placeholder_text = "Yandex OAuth token"
	_token_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if client != null:
		_token_edit.text = client.token
	token_row.add_child(_token_edit)
	var save_btn := Button.new()
	save_btn.text = "Save token"
	save_btn.pressed.connect(_on_save_token)
	token_row.add_child(save_btn)

	var search_row := HBoxContainer.new()
	vbox.add_child(search_row)
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Search tracks"
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.text_submitted.connect(func(_t): _on_source_changed(2))
	search_row.add_child(_search_edit)
	var search_btn := Button.new()
	search_btn.text = "Search"
	search_btn.pressed.connect(_on_search_pressed)
	search_row.add_child(search_btn)

	_source_option = OptionButton.new()
	_source_option.add_item("Liked tracks")
	_source_option.add_item("Playlists")
	_source_option.add_item("Search results")
	_source_option.item_selected.connect(_on_source_changed)
	vbox.add_child(_source_option)

	_status = Label.new()
	vbox.add_child(_status)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)


func _on_save_token() -> void:
	client.save_token(_token_edit.text)
	if client.last_error != "":
		_status.text = client.last_error
	else:
		_status.text = "Token saved"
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
	_set_loading("Loading liked tracks...")
	var tracks: Array = await client.fetch_likes()
	_finish_load(tracks, "No liked tracks")


func load_playlists() -> void:
	_set_loading("Loading playlists...")
	var playlists: Array = await client.fetch_playlists()
	if client.last_error != "":
		_status.text = client.last_error
		return
	_clear_list()
	if playlists.is_empty():
		_status.text = "No playlists"
		return
	for p in playlists:
		var b := Button.new()
		b.text = "%s (%d)" % [p["title"], p["count"]]
		b.pressed.connect(func(): _open_playlist(p["uuid"]))
		_list.add_child(b)
	_status.text = "%d playlists" % playlists.size()


func _open_playlist(uuid: String) -> void:
	_set_loading("Loading playlist...")
	var tracks: Array = await client.fetch_playlist_tracks(uuid)
	_finish_load(tracks, "Playlist is empty")


func run_search() -> void:
	var query := _search_edit.text.strip_edges()
	if query == "":
		_status.text = "Enter a search query"
		return
	_set_loading("Searching...")
	var tracks: Array = await client.search(query)
	_finish_load(tracks, "Nothing found")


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
	_status.text = "%d tracks" % tracks.size()


func _add_track_button(track: Dictionary) -> void:
	var b := Button.new()
	b.text = "%s — %s" % [track["title"], track["artist"]]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func(): track_selected.emit(track))
	_list.add_child(b)


func _clear_list() -> void:
	for child in _list.get_children():
		child.queue_free()
