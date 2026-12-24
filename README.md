# MusHviz

3D аудио-визуализатор в стиле консолей 7-го поколения (PS3 XMB / Xbox 360 Neon).
Godot 4.3+, renderer **Mobile** (Vulkan), экспорт в **APK (Android, arm64-v8a)**.
Всё нативно на GDScript + Godot Shading Language, без плагинов.

## Этап 1

- Проект под Android: Mobile renderer, ориентация Sensor (любая), `screen_keep_on`,
  export preset APK (arm64-v8a, immersive, keep screen on).
- Аудиошины (`default_bus_layout.tres`):
  - `Master`
  - `Music` — локальные файлы / Яндекс (потом) + `AudioEffectSpectrumAnalyzer` (FFT 2048).
  - `Mic` — живой вход с микрофона + `AudioEffectSpectrumAnalyzer`, **громкость -80 dB**,
    чтобы сигнал анализировался, но не выходил в динамики (без эха и свиста).
- `AudioAnalyzer` (autoload): полосы `sub_bass` 20–60 Гц, `bass` 60–250 Гц,
  `mids` 250–2000 Гц, `highs` 2000–16000 Гц, `energy`, детектор бита `beat`.
  Сглаживание fast attack / slow release, публикация в Global Shader Parameters
  (`sub_bass`, `bass`, `mids`, `highs`, `energy`, `beat`).
- `WorldEnvironment`: ACES tonemap + HDR Glow (Screen, threshold 0.9).
- Тестовый шейдер `shaders/bands_debug.gdshader`: 5 HDR-столбцов (>1.0 emissive)
  для проверки анализатора и блюма.
- Локальные файлы `.mp3/.ogg/.wav` через системный `FileDialog` (`use_native_dialog`),
  микрофон через `AudioStreamMicrophone` с runtime-разрешением `RECORD_AUDIO`.
- HUD с учётом Safe Area (`DisplayServer.get_display_safe_area()`).

## Дерево сцены (собирается кодом из `scenes/main.tscn`)

```
Main (Node3D, scripts/main.gd)
├── WorldEnvironment (Environment: ACES, Glow Screen 0.9)
├── Camera3D (0, 0, 3)
├── MeshInstance3D (QuadMesh + bands_debug.gdshader)
├── AudioStreamPlayer "Music" (bus = Music)
├── AudioStreamPlayer "Mic" (bus = Mic, AudioStreamMicrophone)
├── CanvasLayer
│   └── Control (full rect)
│       └── MarginContainer "SafeArea"
│           └── VBoxContainer
│               ├── HBoxContainer: [Files] [Mic] [Yandex (Stage 2)]
│               ├── Control (expand)
│               └── HBoxContainer: [Play/Pause] [Label track]
└── FileDialog (native, mp3/ogg/wav)
```

## Разрешения Android

Godot сам добавляет в манифест `INTERNET` (HTTPRequest) и `RECORD_AUDIO`
(AudioStreamMicrophone). Опасные разрешения запрашиваются в рантайме:
`OS.request_permissions()` в `main.gd`. Для Android 13+ чтение медиа через
системный FileDialog идёт по SAF, дополнительное `READ_MEDIA_AUDIO` не требуется.

## Запуск и сборка APK

1. Открыть проект в Godot 4.3+ (рендерер Mobile уже выбран в `project.godot`).
2. Установить Android export templates (Editor → Manage Export Templates).
3. Export → Android → `build/MusHviz.apk`, либо из CLI:
   `godot --headless --export-release "Android" build/MusHviz.apk`.

## Проверка Этапа 1

- Запустить проект: Must видны 5 тёмных HDR-столбцов.
- `Files` → выбрать mp3/ogg/wav: столбцы должны реагировать на музыку.
- `Mic` → разрешить микрофон: столбцы реагируют на звук вокруг, из динамиков
  ничего не слышно.
- `Play/Pause` управляет активным источником.

## Этап 2 (ветка vibe/stage2-yandex-music, draft PR)

- `scripts/yandex_music_client.gd` — нативный клиент на HTTPRequest:
  - токен OAuth в `user://config.cfg` (поле с маскированием в HUD, без хардкода);
  - `/account/status` (uid), `/users/{uid}/likes/tracks`, `/users/{uid}/playlists/list`,
    `/users/{uid}/playlists/{uuid}`, `/search?type=track`;
  - `/tracks/{id}/download-info` → `downloadInfoUrl` → XML `host/path/ts/s` →
    MD5-подпись `("XGRlBW9FXlekgbPrRHuSiA" + path.substr(1) + s).md5_text()` →
    `https://{host}/get-mp3/{sign}/{ts}{path}` → байты в `AudioStreamMP3.data`;
  - обложки по `coverUri` (`%%` → `400x400`) в `Texture2D`;
  - ошибки: 401/403 (сигнал `authorization_failed`), обрыв сети, недоступный трек.
- `scripts/library_panel.gd` — панель библиотеки: токен, поиск, «Мне нравится», плейлисты.
- `scripts/main.gd` — воспроизведение с Яндекс, обложка + название/исполнитель в HUD,
  предзагрузка следующего трека в очереди и авто-переход к нему.

Проверка сети без токена: запросы с невалидным токеном корректно возвращают
понятную ошибку 401 (протестировано реальными HTTPS-запросами).
Полный цикл скачивания MP3 требует валидного токена пользователя.

## Этап 3 (PS3 Silk Waves + тач-жесты)

- `scripts/silk_waves.gd` — 3 слоя шёлковых лент (`PlaneMesh` 64x32, `FACE_Z`),
  вершинная деформация от частот + лёгкий value-noise (без циклов),
  полупрозрачность и Fresnel/HDR-края (>1.0) в `shaders/silk_wave.gdshader`.
- `GPUParticles3D` искры (64 частицы): скорость растёт с `highs`.
- Тач-жесты в `main.gd` (`_unhandled_input`, чтобы не конфликтовать с UI):
  - одиночный тап по пустому экрану — показ/скрытие HUD (с задержкой 0.3 с
    для отличия от двойного тапа), автоскрытие через 4 с бездействия,
    если закрыта панель библиотеки;
  - свайп одним пальцем — вращение камеры (`CameraRig`);
  - щипок двумя пальцами — интенсивность bloom (`glow_intensity`, 0.1–3.0);
  - двойной тап — вспышка частиц + смена цветовой палитры (3 пресета).
- `shaders/bands_debug.gdshader` остаётся как тестовый стенд Этапа 1.

## Этап 4 (Xbox 360 Neon + геймпад)

- `scripts/neon_mode.gd` — src `SubViewport` (half res, own world) с неоновым тором
  и 6 симметричными «лучами» (`neon_shape.gdshader`, HDR-эмиссия от mids/beat);
  два `SubViewport` в ping-pong (`UPDATE_ONCE` по очереди): `neon_feedback.gdshader`
  смешивает источник с предыдущим кадром (зум 0.99, вращение, fade 0.93, swirl);
  результат показывается на кваде перед камерой, bloom — из `WorldEnvironment`.
  `hdr_2d` в Godot 4.3 отсутствует, поэтому фидбек в LDR; порог glow 0.9 всё равно даёт свечение.
- Кнопка **Mode: Silk / Neon** переключает пресеты.
- Свайп в Neon-режиме дополнительно закручивает шлейфы (`add_swirl`).
- Двойной тап / кнопка A геймпада — вспышка текущего режима.
- Геймпад: левый стик — камера, правый триггер — bloom, левый триггер — скорость волн Silk.

## Дальше

- Этап 2: `YandexMusicClient.gd` (OAuth, плейлисты, MP3-поток, обложки) + мобильный HUD.
- Этап 3: PS3 Silk Waves + тач-жесты.
- Этап 4: Xbox 360 Neon (SubViewport feedback, геймпад).
- Этап 5: Orbital / Gaia, оптимизация FPS, релизный чек-лист APK.
