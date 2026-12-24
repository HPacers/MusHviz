extends Node
## YandexMusicClient — нативный клиент Яндекс Музыки на HTTPRequest.
## Токен хранится в user://config.cfg (никогда в коде).
## API: account/status, likes, playlists, search, download-info -> MD5-podpis -> MP3.

signal authorization_failed

const API := "https://api.music.yandex.net"
const SIGN_SALT := "XGRlBW9FXlekgbPrRHuSiA"
const CONFIG_PATH := "user://config.cfg"

# Коды сетевых ошибок HTTPRequest (эмпирически проверены на Godot 4.3).
const NET_ERROR_TEXT := {
	1: "Сеть недоступна",
	2: "Ошибка соединения",
	3: "Не удалось решить DNS-имя сервера",
	4: "Не удалось подключиться к серверу",
}

var token := ""
var uid := 0
var last_error := ""


func _ready() -> void:
	load_token()


func is_authorized() -> bool:
	return token != ""


## Очищает токен от пробелов, кавычек и префиксов «OAuth» / «Bearer».
static func sanitize_token(raw: String) -> String:
	var clean := raw.strip_edges().trim_prefix("\"").trim_prefix("'").trim_suffix("\"").trim_suffix("'")
	if clean.begins_with("OAuth "):
		clean = clean.substr(6).strip_edges()
	elif clean.begins_with("Bearer "):
		clean = clean.substr(7).strip_edges()
	return clean


## Проверяет токен запросом /account/status, не сохраняя его.
func validate_token(p_token: String) -> bool:
	var old_token := token
	token = p_token
	uid = 0
	var ok := await fetch_uid() != 0
	if not ok:
		token = old_token
	return ok


func save_token(new_token: String) -> void:
	token = sanitize_token(new_token)
	var config := ConfigFile.new()
	config.set_value("yandex", "token", token)
	var err := config.save(CONFIG_PATH)
	last_error = "" if err == OK else "Не удалось сохранить конфиг: %d" % err


func load_token() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) == OK:
		token = config.get_value("yandex", "token", "")


func clear_token() -> void:
	token = ""
	var config := ConfigFile.new()
	config.set_value("yandex", "token", "")
	config.save(CONFIG_PATH)


## GET-запрос. Возвращает Dictionary: ok, status, body (PackedByteArray).
## При ошибке сети/HTTP выставляет last_error и возвращает ok=false.
func _http_get(url: String, authorize := true) -> Dictionary:
	var headers := PackedStringArray()
	if authorize:
		if not is_authorized():
			last_error = "Токен не задан"
			return {"ok": false}
		headers.append("Authorization: OAuth " + token)
	var req := HTTPRequest.new()
	add_child(req)
	var err := req.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		req.queue_free()
		last_error = "HTTPRequest failed to start: %d" % err
		return {"ok": false}
	var result: Array = await req.request_completed
	req.queue_free()
	var net_result: int = result[0]
	var status: int = result[1]
	var body: PackedByteArray = result[3]
	# 0 = успешный результат HTTPClient (enum Result в 4.3 не экспортируется в ClassDB).
	if net_result != 0:
		var reason: String = NET_ERROR_TEXT.get(net_result, "сетевая ошибка %d" % net_result)
		last_error = "%s. Проверьте интернет-соединение. (%s)" % [reason, url]
		return {"ok": false}
	if status == 401 or status == 403:
		last_error = "Сервер отклонил токен (HTTP %d). Проверьте, что он скопирован полностью, без префикса «OAuth» и лишних пробелов" % status
		authorization_failed.emit()
		return {"ok": false, "auth": false}
	if status < 200 or status >= 300:
		last_error = "Ошибка HTTP %d: %s" % [status, url]
		return {"ok": false, "status": status}
	last_error = ""
	return {"ok": true, "status": status, "body": body}


func _get_json(url: String, authorize := true) -> Variant:
	var res := await _http_get(url, authorize)
	if not res["ok"]:
		return null
	var data: Variant = JSON.parse_string(res["body"].get_string_from_utf8())
	if data == null:
		last_error = "Некорректный ответ сервера: " + url
	return data


func fetch_uid() -> int:
	var data: Variant = await _get_json(API + "/account/status")
	if data == null or not (data is Dictionary):
		return 0
	uid = int(data.get("uid", 0))
	if uid == 0:
		last_error = "Не удалось получить uid пользователя"
	return uid


func ensure_uid() -> bool:
	if uid != 0:
		return true
	return await fetch_uid() != 0


## Нормализует ответ API (в т.ч. обёртку {"track": {...}}) в плоский словарь.
func normalize_track(raw: Dictionary) -> Dictionary:
	var t: Dictionary = raw.get("track", raw)
	var artists := PackedStringArray()
	for a in t.get("artists", []):
		artists.append(a.get("name", ""))
	var cover := ""
	var cover_uri: String = t.get("coverUri", "")
	if cover_uri != "":
		cover = "https://" + cover_uri.replace("%%", "400x400")
	return {
		"id": int(t.get("id", 0)),
		"title": t.get("title", "Unknown"),
		"artist": ", ".join(artists),
		"cover": cover,
		"duration_ms": int(t.get("durationMs", 0)),
	}


func _normalize_list(items: Array) -> Array:
	var result: Array = []
	for item in items:
		if item is Dictionary:
			result.append(normalize_track(item))
	return result


func fetch_likes() -> Array:
	if not await ensure_uid():
		return []
	var data: Variant = await _get_json(API + "/users/%d/likes/tracks" % uid)
	if data == null or not (data is Dictionary):
		return []
	return _normalize_list(data.get("tracks", []))


func fetch_playlists() -> Array:
	if not await ensure_uid():
		return []
	var data: Variant = await _get_json(API + "/users/%d/playlists/list" % uid)
	if data == null or not (data is Dictionary):
		return []
	var result: Array = []
	for p in data.get("playlists", []):
		if p is Dictionary:
			result.append({
				"uuid": p.get("uuid", ""),
				"title": p.get("title", "Playlist"),
				"count": int(p.get("trackCount", 0)),
			})
	return result


func fetch_playlist_tracks(playlist_uuid: String) -> Array:
	if not await ensure_uid():
		return []
	var data: Variant = await _get_json(API + "/users/%d/playlists/%s" % [uid, playlist_uuid])
	if data == null or not (data is Dictionary):
		return []
	var playlist: Dictionary = data.get("playlist", {})
	return _normalize_list(playlist.get("tracks", []))


func search(query: String) -> Array:
	var data: Variant = await _get_json(API + "/search?text=" + query.uri_encode() + "&type=track&page=0")
	if data == null or not (data is Dictionary):
		return []
	var result: Dictionary = data.get("result", {})
	return _normalize_list(result.get("tracks", []))


func _xml_tag(text: String, tag: String) -> String:
	var regex := RegEx.new()
	regex.compile("<" + tag + ">(.*?)</" + tag + ">")
	var found := regex.search(text)
	return found.get_string(1) if found != null else ""


## download-info -> downloadInfoUrl -> XML (host/path/ts/s).
func get_download_info(track_id: int) -> Dictionary:
	var data: Variant = await _get_json(API + "/tracks/%d/download-info" % track_id)
	if data == null or not (data is Dictionary):
		return {}
	var infos: Array = data.get("downloadInfo", [])
	if infos.is_empty():
		last_error = "Трек %d недоступен для скачивания" % track_id
		return {}
	var info_url := ""
	var best_bitrate := -1
	for info in infos:
		if not (info is Dictionary):
			continue
		if info.get("codec", "mp3") != "mp3":
			continue
		var bitrate := int(info.get("bitrate", 0))
		if bitrate >= best_bitrate:
			best_bitrate = bitrate
			info_url = info.get("downloadInfoUrl", "")
	if info_url == "" and not infos.is_empty() and infos[0] is Dictionary:
		info_url = infos[0].get("downloadInfoUrl", "")
	if info_url == "":
		last_error = "Не найдена ссылка на скачивание трека %d" % track_id
		return {}
	var res := await _http_get(info_url, false)
	if not res["ok"]:
		return {}
	var xml: String = res["body"].get_string_from_utf8()
	var host := _xml_tag(xml, "host")
	var path := _xml_tag(xml, "path")
	var ts := _xml_tag(xml, "ts")
	var s := _xml_tag(xml, "s")
	if host == "" or path == "" or ts == "" or s == "":
		last_error = "Повреждённый ответ download-info для трека %d" % track_id
		return {}
	return {"host": host, "path": path, "ts": ts, "s": s}


func get_stream_url(track_id: int) -> String:
	var info := await get_download_info(track_id)
	if info.is_empty():
		return ""
	var path: String = info["path"]
	var sign: String = (SIGN_SALT + path.substr(1) + info["s"]).md5_text()
	return "https://%s/get-mp3/%s/%s%s" % [info["host"], sign, info["ts"], path]


func download_track(track_id: int) -> AudioStreamMP3:
	var url := await get_stream_url(track_id)
	if url == "":
		return null
	var res := await _http_get(url, false)
	if not res["ok"]:
		return null
	var stream := AudioStreamMP3.new()
	stream.data = res["body"]
	return stream


func load_cover_texture(cover_url: String) -> Texture2D:
	if cover_url == "":
		return null
	var res := await _http_get(cover_url, false)
	if not res["ok"]:
		return null
	var image := Image.new()
	if image.load_jpg_from_buffer(res["body"]) != OK and image.load_png_from_buffer(res["body"]) != OK:
		last_error = "Не удалось декодировать обложку"
		return null
	return ImageTexture.create_from_image(image)
