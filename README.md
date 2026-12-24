# MusHviz

3D аудио-визуализатор в стиле консолей 7-го поколения (PS3 XMB / Xbox 360 Neon).
Godot 4.3+, renderer **Mobile** (Vulkan), экспорт в **APK (Android, arm64-v8a)**.
Всё нативно на GDScript + Godot Shading Language, без плагинов.

## Этап 1 (текущий)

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

## Дальше

- Этап 2: `YandexMusicClient.gd` (OAuth, плейлисты, MP3-поток, обложки) + мобильный HUD.
- Этап 3: PS3 Silk Waves + тач-жесты.
- Этап 4: Xbox 360 Neon (SubViewport feedback, геймпад).
- Этап 5: Orbital / Gaia, оптимизация FPS, релизный чек-лист APK.
