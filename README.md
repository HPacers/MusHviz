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
  Сглаживание fast attack / slow release. Значения отправляются в **uniform'ы
  шейдеров** через `AudioAnalyzer.push_to_material()` (явная регистрация
  глобальных шейдерных параметров в рантайме Godot 4.3 не работает, поэтому
  глобальные параметры шейдеров не используются).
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

Разрешения явно заданы в `export_presets.cfg`: `permissions/internet=true`,
`permissions/record_audio=true`, `permissions/read_external_storage=true`, а
`READ_MEDIA_AUDIO` (Android 13+) — через `permissions/custom_permissions`.
Важно: Godot добавляет INTERNET автоматически **только в remote-debug сборки**.
Разрешения запрашиваются в рантайме: `OS.request_permissions()` при запуске,
при нажатии «Микрофон» / «Файлы», если доступа ещё нет.
Файловый диалог внутренний (`use_native_dialog=false`), стартовая папка —
`/storage/emulated/0` на Android.

## Интерфейс (переработан)

- `project.godot`: `stretch/mode="canvas_items"`, `aspect="expand"`, базовый размер
  720x1280 — UI масштабируется под плотность экрана телефона (раньше контролы были крошечными).
- `scripts/ui_theme.gd`: тёмная полупрозрачная тема XMB/Frutiger Aero, неоновый accent,
  шрифт 30, кнопки и поля ввода высотой 76 px под палец.
- HUD: верхняя панель (бренд + OptionButton пресета Silk/Neon/Orbital), ряд крупных
  кнопок источников (Яндекс / Файлы / Микрофон), нижняя панель плеера
  (обложка 96 px, название/исполнитель с обрезкой, Play/Pause), статус с переносом строки.
- Панель библиотеки — полупрозрачная шторка с отступами 24 px и кнопкой «Закрыть»,
  а не полноэкранная заливка; длинные названия треков обрезаются многоточием.
- **HUD выдвижной, а не пропадает**: автоскрытия нет; одиночный тап по пустому
  экрану или кнопка «Меню» (всегда видна справа) плавно задвигают/выдвигают панель.
- Токен перед сохранением очищается (убираются пробелы, кавычки, префиксы
  «OAuth»/`Bearer`) и **проверяется запросом /account/status**; только рабочий
  токен сохраняется в `user://config.cfg`.
- Интерфейс на русском; Safe Area пересчитывается из физических в логические пиксели
  с учётом stretch-коэффициента.
- Ошибки сети и API выводятся понятными сообщениями на русском.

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

## Этап 5 (Orbital / Gaia + финальная полировка)

- `scripts/orbital_mode.gd` — сфера 64x32 с `orbital_planet.gdshader`
  (Fresnel-атмосфера, «огородние огни» на noise, energy-сетка от mids/beat),
  4 вращающихся спектральных кольца: интенсивность каждого следует своей полосе
  (sub_bass/bass/mids/highs), звёздное небо на `starfield.gdshader` (sky).
- Кнопка Mode cycling: Silk → Neon → Orbital → Silk.
- Двойной тап / кнопка A — вспышка текущего режима (в Orbital — пульс атмосферы).
- Оптимизация: `Engine.max_fps = 60`, half-res фидбек, лёгкие шейдеры без циклов,
  arm64-v8a только.

## Ограничения Godot 4.3 на Android

- `FileAccessAndroid` читает только ассеты, запакованные в APK, и не умеет писать в `user://`.
  Внешние аудиофайлы с телефона через `FileAccess` прочитать нельзя, конфиг между перезапусками не сохраняется.
- Поэтому на Android кнопка «Файлы» показывает объяснение, а токен Яндекс работает только в текущей сессии.
- Полная поддержка внешних файлов и постоянного конфига требует кастомного Android-плагина на Java со сборкой через Gradle (отдельная большая задача).

## Чек-лист релизной сборки APK

1. Godot 4.3+ → Editor → Manage Export Templates → установить Android templates.
2. Export → Android (`export_presets.cfg` уже в проекте): arm64-v8a, `package/signed=true`,
   `com.mushviz.app`, результат `build/MusHviz.apk`.
   CLI: `godot --headless --export-release "Android" build/MusHviz.apk`.
3. Для установки достаточно debug-подписи; для Google Play нужен собственный keystore.
4. Права: INTERNET и RECORD_AUDIO добавляются манифестом автоматически,
   опасные запрашиваются в рантайме; аудио с телефона читается через SAF.
5. На устройстве проверить: 60 FPS и нагрев, Safe Area/вырезы, обе ориентации,
   микрофон без эха, токен Яндекс в HUD, геймпад (если есть).
6. Токен хранится только в `user://config.cfg` на устройстве, не в репозитории.

## Дальше

- Этап 2: `YandexMusicClient.gd` (OAuth, плейлисты, MP3-поток, обложки) + мобильный HUD.
- Этап 3: PS3 Silk Waves + тач-жесты.
- Этап 4: Xbox 360 Neon (SubViewport feedback, геймпад).
- Этап 5: Orbital / Gaia, оптимизация FPS, релизный чек-лист APK.
