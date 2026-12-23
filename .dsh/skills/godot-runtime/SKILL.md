---
name: godot-runtime
description: Run, capture and diagnose the ProjectRPG Godot 4.8 prototype using the verified local executable, real graphical rendering, bounded capture modes and separate user data.
---

# Godot Runtime — ProjectRPG Playable Prototype 0.1

## Когда использовать

Для запуска и диагностики **реального** ProjectRPG-клиента, проверки рендера, снимков viewport, F8, разрешений, FPS и загрузки сцены. Skill документирует фактически использованные в Playable Prototype 0.1 команды и выявленные ограничения. Он не расширяет разрешения на установки, новые модели, генерацию или сеть.

## Проверенный runtime

- Godot `4.8.stable.official.6b1d9928d`.
- GUI exe: `C:\GameDev\Tools\Godot\Godot_v4.8-stable_win64.exe`; console shim: `...\Godot_v4.8-stable_win64_console.exe`.
- Это копии из `ProjectAeria\tools\godot`; SHA-256 GUI `8C7728414C31641C0CE9411DC0E00F2F06915890D7FBF94E63B6592379EE491C`, console `ED6B4FF9746751385A42427BC2000307002A220D3672A9AED9C0FEA44669527E`. Исходная установка не изменяется.
- Корень Godot-проекта — **`C:\GameDev\ProjectRPG\client`** (`res://`). Не помещать `project.godot` в корень репозитория: runtime PNG, тесты и шейдеры должны лежать внутри `client/`.
- Renderer `gl_compatibility`; на этом ПК OpenGL 3.3 NVIDIA 621.47/RTX 3060 Ti. Реальный renderer проверяется по выводу `OpenGL API ... Using Device: NVIDIA`.
- Имя приложения в project settings: `ProjectRPG - Playable Prototype 0.1`. Неэкспортированный debug-запуск добавляет к OS-заголовку ` (DEBUG)` — это нормальное поведение Godot, не другое приложение.
- `user://` = `C:\Users\<user>\AppData\Roaming\ProjectRPG_PlayablePrototype_0_1\`. Не подменять его путями ProjectAeria и не удалять чужие сохранения.

## Запуск для владельца

Дважды щёлкнуть `C:\GameDev\ProjectRPG\PLAY_GAME.bat`. Он проверяет exe и `client\project.godot`, затем `start` GUI exe с `--windowed --resolution 1280x720`. Из терминала: `PLAY_GAME.bat --smoke-test` использует console exe headless и завершается сам. Бат поддерживается только в ASCII/CRLF: кириллица в UTF-8 без BOM и скобки внутри echo-блоков ломали разбор cmd; не возвращать их в launcher без проверки.

## Рабочие команды

Из `C:\GameDev\ProjectRPG`:

```powershell
$g = 'C:\GameDev\Tools\Godot\Godot_v4.8-stable_win64_console.exe'

# Импорт/скан новых ассетов и uid, затем быстрый smoke
& $g --headless --path client --editor --quit --log-file generated/reports/prototype_0_1/import.log
& $g --headless --path client --quit-after 40 --log-file generated/reports/prototype_0_1/smoke.log

# Проверка компиляции одного скрипта
& $g --headless --path client --check-only --script res://scripts/core/game_root.gd

# Реальная графика: официальная серия, один кадр или замер FPS
& $g --path client --resolution 1280x720 -- --capture-suite=C:/GameDev/ProjectRPG/screenshots/prototype_0_1
& $g --path client --resolution 1440x900 -- --resolution-shot=C:/GameDev/ProjectRPG/screenshots/prototype_0_1/resolutions/green_plaza_1440x900.png
& $g --path client --resolution 1280x720 -- --benchmark-out=C:/GameDev/ProjectRPG/generated/reports/prototype_0_1/performance_1280x720.json
```

`--capture-suite=` запускает `scripts/core/capture_director.gd`: реальные viewport PNG, состояния HUD/портала/масштабов/отладки, 6.4-секундная запись настоящего маршрута. Это вспомогательный режим приложения, а не отдельная поддельная сцена. Аргументы после `--` читаются через `OS.get_cmdline_user_args()`.

## Рендер, разрешения и захват

- `project.godot`: viewport `1280x720`, `canvas_items`, `aspect=expand`. В 1280×720 логический размер 1280×720; 1440×900 окно даёт логические1280×800 без чёрных полос; 1920×1080 — физический PNG1920×1080 при логических1280×720 и равномерном масштабе1.5.
- Capture: после `await RenderingServer.frame_post_draw` брать `get_viewport().get_texture().get_image()` и сохранять PNG. Проверять фактические размеры в `capture_manifest.json`, а изображения — через `read_image`.
- F8 сохраняет `user://screenshots/luna_<timestamp>.png`; после проверки собственный тестовый снимок можно удалить только как свой артефакт. Пользовательские снимки не удалять.
- Графический захват PNG заметно нагружает кадр. Значение FPS в отладочной панели сразу после серии снимков может быть переходным; для честного замера использовать `--benchmark-out=` без захвата и дать прогреву/idle-интервалу устояться. Фактический результат 0.1: около60 FPS idle/moving, mean16.67мс, p9516.8мс, vsync on.

## Подводные камни, уже встреченные

1. `--headless` без реального окна даёт dummy display/viewport, отличный от1280×720. Headless пригоден для логики/физики/UI-сигналов, но не для доказательства пикселей или window FPS. QA отдельно настраивает root.size для логики и запускает реальный GL для графики.
2. `Camera2D.zoom=1.25` — часть контракта масштаба: body world px = screen px/1.25. Не менять zoom в одном месте без пересчёта visual cutout, камеры, collision debug.
3. Мир — сырой B3 `1280x704`; не использовать `MOCKUP_B_GREEN_NO_HUD.png` как фон: в нём вклеен герой. Проверено попиксельно.
4. После `add_child` у сцен с `_ready` уже созданы дочерние узлы; `GameRoot` затем вызывает `setup` камеры/HUD/портала. Не дублировать детей при повторном `_ready`.
5. При добавлении/удалении `class_name` нужен editor scan/import, иначе старый `.godot` class cache даёт ложные ошибки. `.godot/` не коммитится; `.png.import` и `.uid` — полезные метаданные проекта.
6. Новые PNG-ассеты копировать только выборочно в `client/prototype_assets/`, обновляя `PROVENANCE.json`; не коммитить generated целиком.

## Границы

Не запускать ComfyUI/SDXL этой командой, не скачивать Godot, не менять глобальные настройки. Прототип — 2D runtime с рисованной 2.5D-подачей; отсутствие ошибок запуска не является визуальной приёмкой. Реальные кадры обязан оценить визуальный контроль/независимый QA.
