extends RefCounted
## Загрузка аудиофайлов из внешнего хранилища телефона (SAF / FileDialog).
## MP3 и OGG отдаются как есть (data = bytes),
## WAV парсится минимально, чтобы заполнить AudioStreamWAV корректными полями.


static func load_audio(path: String) -> AudioStream:
	var ext := path.get_extension().to_lower()
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		push_error("MusHviz: failed to read file: " + path)
		return null
	match ext:
		"mp3":
			var mp3 := AudioStreamMP3.new()
			mp3.data = bytes
			return mp3
		"ogg":
			var ogg := AudioStreamOggVorbis.new()
			ogg.data = bytes
			return ogg
		"wav":
			return _load_wav(bytes)
	push_error("MusHviz: unsupported extension: " + ext)
	return null


static func _load_wav(bytes: PackedByteArray) -> AudioStreamWAV:
	if bytes.slice(0, 4) != "RIFF".to_ascii_buffer() or bytes.slice(8, 12) != "WAVE".to_ascii_buffer():
		push_error("MusHviz: not a RIFF/WAVE file")
		return null
	var format := AudioStreamWAV.FORMAT_16_BITS
	var channels := 2
	var mix_rate := 44100
	var data := PackedByteArray()
	var pos := 12
	while pos + 8 <= bytes.size():
		var id := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var size := int(bytes.slice(pos + 4, pos + 8).decode_u32(0))
		var chunk := bytes.slice(pos + 8, mini(pos + 8 + size, bytes.size()))
		if id == "fmt ":
			var audio_format := chunk.decode_u16(0)
			channels = chunk.decode_u16(2)
			mix_rate = int(chunk.decode_u32(4))
			var bits := chunk.decode_u16(14)
			if audio_format == 1 and bits == 8:
				format = AudioStreamWAV.FORMAT_8_BITS
			elif audio_format == 1 and bits == 16:
				format = AudioStreamWAV.FORMAT_16_BITS
			else:
				push_error("MusHviz: unsupported WAV format %d / %d bits (PCM 8/16 only)" % [audio_format, bits])
				return null
		elif id == "data":
			data = chunk
		pos += 8 + size + (size % 2)
	if data.is_empty():
		push_error("MusHviz: WAV file has no data chunk")
		return null
	var wav := AudioStreamWAV.new()
	wav.format = format
	wav.stereo = channels == 2
	wav.mix_rate = mix_rate
	wav.data = data
	return wav
