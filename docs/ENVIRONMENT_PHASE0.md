# ProjectRPG — диагностика среды, Phase 0

**Дата проверки:** 2026-12-23, ~18:17–18:22 (Europe/Moscow). **Режим:** только локальное чтение; ничего не устанавливалось, не скачивалось, не менялось (кроме создаваемых документов ProjectRPG). ProjectAeria и References не изменялись.

> **Историческое обновление 2026-12-23 (Game Development Core 1.0, на тот момент):** статус workspace/инструкций был уточнён без изменения приведённого ниже диагностического снимка. Текущая сессия работает в `C:\GameDev\ProjectRPG`; `AGENTS.md` автозагружен, шесть локальных проектных Skills установлены и обнаружены без перезапуска. На тот момент игровой код, `project.godot`, установка программ и генерация изображений ещё не выполнялись. См. `memory/PROGRESS.md`, `memory/DECISIONS.md` D-030…D-032; новый статус — в следующем обновлении.

> **Историческое обновление 2026-12-23 (Game Development Infrastructure 1.0, на тот момент):** приведённый ниже снимок оборудования и research-статусов сохранён как история. По H-09/D-033 установлены Git for Windows Portable v2.56.1.windows.2 и ComfyUI Windows Portable NVIDIA v0.49.0; создан локальный Git-репозиторий ProjectRPG. Python 3.13.14 / PyTorch 2.14.1+cu130 ComfyUI видел RTX 3060 Ti, `/system_stats`, `/object_info`, `/queue` проверены. Встроенный Python DSH не изменялся. На тот момент модели не загружались, генерация не проверялась. Актуальные детали — ниже, в обновлении AI Art, и в `memory/PROGRESS.md`.

> **Актуальное обновление 2026-12-23 (AI Art Generation Core 1.0):** по ограниченному разрешению H-10/D-036 установлена ровно одна модель SDXL Base 1.0 (`C:\GameDev\Tools\ComfyUI\ComfyUI\models\checkpoints\sd_xl_base_1.0.safetensors`, SHA-256 сверен, вне Git), создан локальный адаптер `tools/art/*` и Skills 07–08. Реально сгенерированы три концепта PNG+JSON, GPU NVIDIA использовалась, история ComfyUI — success; изображения проверены через `read_image`, но не утверждены. OOM/ошибок нет; пик VRAM около 7,6 GiB из 8. Игровой код/Godot, другие модели/пакеты/программы, изменения DSH Python/профиля/ProjectAeria/References отсутствуют. Актуальные детали — `docs/AI_ART_GENERATION.md`, `docs/AI_ART_TEST_RESULTS.md`, `memory/PROGRESS.md`.

## 1. Оборудование `[ИЗМ]`

| Параметр | Значение | Источник |
|---|---|---|
| GPU | **NVIDIA GeForce RTX 3060 Ti** (WDDM) | `nvidia-smi`, WMI |
| VRAM всего | **8192 MiB (8 GiB)** | `nvidia-smi --query-gpu=memory.total` |
| VRAM свободно на момент проверки | **≈5532 MiB** (использовано 2493 MiB; повторный замер — 2509 MiB used ≈ 5683 MiB free) | `nvidia-smi`; значение динамическое |
| Драйвер NVIDIA | **621.47** (NVIDIA-SMI 621.47, KMD 621.47); WMI: 32.0.16.2147, дата 28.11.2026 | `nvidia-smi`, WMI |
| CUDA (поддержка драйвера) | **CUDA UMD Version 13.5** (NVIDIA-SMI); `nvcc`/CUDA Toolkit **не установлены** | `nvidia-smi`; поиск каталогов CUDA/nvcc |
| RAM всего | **33 479 136 KB ≈ 31,93 GiB** (32 ГБ) | `Win32_OperatingSystem.TotalVisibleMemorySize` |
| RAM доступно | **17 481 348 KB ≈ 16,67 GiB** | `FreePhysicalMemory` (динамическое) |
| CPU | **AMD Ryzen 5 5600 6-Core Processor**, 6 ядер / 12 потоков, 3,5 ГГц | WMI |
| Диск C: | NTFS, всего **681,67 GB**, свободно **486,8 GB** | `Win32_LogicalDisk` |
| Другие диски | в системе виден только `C:` (DriveType=3); других логических дисков не обнаружено | `Win32_LogicalDisk` |
| ОС | Windows 11 Pro, 10.0.26300 | WMI |
| Администратор? | **нет** (`isAdmin=False` для текущего процесса) | проверка WindowsPrincipal |

**Осторожно:** WMI `AdapterRAM` показывает 4 293 918 720 байт (≈4 ГБ) — это переполнение 32-битного поля; **реальный объём — 8192 MiB по nvidia-smi**. Не использовать WMI AdapterRAM для оценки VRAM.

## 2. Python, CUDA, изолированные окружения, AI-графика

| Проверка | Результат |
|---|---|
| Отдельный Python в PATH | `python`/`python3` → 0-байтовые заглушки `WindowsApps`; `py` отсутствует; в реестре PythonCore — пусто; типовые каталоги Python не найдены → **отдельный Python не обнаружен** |
| Python DSH | встроенный **3.12.14**: `%USERPROFILE%\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe`; **не изменять** |
| pip / venv | pip 26.2.1, модуль `venv` доступен, `ensurepip` доступен → **изолированное окружение создать возможно** (в каталоге проекта/инструментов, не трогая базовый Python; пока не создавалось) |
| PyTorch / diffusers / transformers / xformers | в встроенном Python **отсутствуют**; ComfyUI/генераторы не найдены; модели не найдены |
| onnxruntime | 1.32.0 есть (не генератор; моделей/OCR нет) |
| CUDA Toolkit / `nvcc` | **отсутствуют**; CUDA-каталоги NVIDIA не найдены |
| PyTorch + CUDA | Драйвер поддерживает CUDA 13.5; ComfyUI portable официально поставляет PyTorch CUDA 13.0 + Python 3.13; системный CUDA Toolkit обычно не требуется. Всё равно требуется загрузка/установка с подтверждением. |
| Генерация изображений в текущих инструментах DSH | **нет**: среди доступных инструментов нет image generation/editing; MCP-серверы не подключены; `read_image` — только просмотр изображений, **не генерация**. `image-offload` — компрессия контекста, не генератор. |
| Локальные изображения/модели | ComfyUI, Stable Diffusion, Fooocus, InvokeAI, Automatic1111, модели `.safetensors/.ckpt/.gguf` в проверенных каталогах не найдены (поиск ограниченный; не полный обход диска) |
| Внешние/платные сервисы | не проверялись/не подключались; бюджет 0; платные API запрещены без разрешения |

### 2.1. Вывод по ComfyUI `[ПРЕДП]`

- **Аппаратно подходит:** RTX 3060 Ti с **8 ГБ VRAM**, 32 ГБ RAM, 486,8 ГБ свободно на C:, драйвер 621.47 с CUDA UMD 13.5 (новый; поддерживает CUDA 13.0 из актуального portable).
- **Рекомендуемый вариант:** официальный **ComfyUI Portable for Windows — standard portable для NVIDIA** (CUDA 13.0, Python 3.13; включает `python_embeded`, PyTorch, ComfyUI; распаковать 7-Zip, запускать `run_nvidia_gpu.bat`). Не требует отдельного Python, администратора, системного CUDA Toolkit; браузер Chrome/Edge для веб-интерфейса `http://127.0.0.1:8188`.
- **Диск:** ориентировочно несколько ГБ на распакованную программу/PyTorch, плюс **10–30+ ГБ** на стартовый набор моделей (SD 1.5/SDXL, VAE, ControlNet/LoRA/апскейлеры); для большой библиотеки — 50+ ГБ. Свободных 486,8 ГБ достаточно; точный объём зависит от выбранных моделей. Модели требуют отдельной загрузки и проверки лицензий; сейчас не скачивались.
- **Ограничения:** 8 ГБ VRAM — подходит для SD 1.5/SDXL-класса с оптимизациями, но крупные современные модели (FLUX и др.) и видео будут тяжелее/медленнее; точная производительность не проверялась. Облачные сервисы/платные API не подключать. Консистентность персонажа, альфа-слои, ретушь — отдельная ручная работа; ComfyUI не гарантирует «готовый аниме-арт». Перед установкой/загрузкой моделей — отдельное подтверждение владельца.
- **Альтернатива:** локальный venv на базе встроенного Python (не изменяя его) + PyTorch; но ComfyUI portable проще и изолированнее для владельца. Выбор — после решения об арт-источнике.

## 3. Инструменты: доступно / отсутствует

| Категория | Доступно | Отсутствует/не проверено |
|---|---|---|
| Движок | Godot **4.8.stable.official.6b1d9928d** в `ProjectAeria\tools\godot` (GUI/console, headless; не изменять ProjectAeria; для нового проекта — отдельная копия/установка после решения) | шаблоны экспорта Godot — каталог пуст; Android SDK/JDK/adb — нет |
| Видео/изображения | Python 3.12.14, OpenCV 5.1.0 (FFmpeg prebuilt), Pillow 12.3.0, numpy 2.3.5, onnxruntime 1.32.0; 7-Zip; Chrome/Edge; OBS Studio 33.0.3 (запущен, не трогали) | FFmpeg/ffprobe CLI; ImageMagick; imageio/moviepy; Krita/GIMP/Aseprite/Inkscape/Blender/Audacity; ImageMagick |
| Пакетный менеджер | winget 1.30.320 (доступен; ничего не устанавливал) | Chocolatey/Scoop не проверялись |
| Pytorch/AI | — | torch/diffusers/transformers/xformers, ComfyUI, модели — не найдены; локальная генерация недоступна |
| Git | — | Git отсутствует; `.git` нет |
| DSH | 0.3.0-rc.4, профиль desktop, HMR активен; `plugin_manager`, `cordis_inspect`, `read_image`, `pwsh`, субагенты; `skill-filesystem` и `agent-instructions` включены и активны с 2026-12-23 (по подтверждению владельца, `application:"applied"`, без перезапуска). **GDC 1.0:** шесть локальных Skills установлены/обнаружены; `AGENTS.md` автозагружается в текущей сессии с cwd ProjectRPG, новая сессия для активации не нужна | MCP не подключать; программы не устанавливать; игры/игрового кода нет (на момент первичной диагностики Skills ещё не были созданы) |

## 4. DSH workspace и постоянные инструкции (состояние)

### Актуальное обновление GDC 1.0 (2026-12-23)

- Текущая сессия DSH работает в `C:\GameDev\ProjectRPG`; `AGENTS.md` автоматически передан в контекст как инструкции рабочей области, после дополнения DSH прислал обновлённую версию.
- `include:skill-filesystem`, `include:agent-instructions` и реестр `include:skill` активны. Шесть Skills Game Development Core 1.0 (6 `SKILL.md` + 13 references) созданы и проверены; каталог доступных Skills обновился в текущей сессии; безопасная загрузка `game-project-memory` и `game-camera-composition` успешна.
- Глобальный профиль/настройки DSH в рамках GDC 1.0 не изменялись; новая сессия для активации Skills не требуется.

### Исторический снимок предыдущей сессии (сохранён для контекста)

- Текущий **workspace DSH** — `default-workspace` (сессия создана там; cwd — `%USERPROFILE%\Documents\deepseek-harness\default-workspace`). Смена текущего каталога в PowerShell **не** меняет workspace DSH.
- `C:\GameDev\ProjectRPG` — существующий каталог; DSH поддерживает добавление рабочей области через GUI (**«Добавить рабочую область»** → выбрать каталог → открывается новая сессия с cwd этой области). Автоматически инструментами агента создать/переключить workspace нельзя (нет workspace-инструмента; cwd фиксируется в заголовке сессии при создании). Пошаговая инструкция — в `memory/PROGRESS.md` и итоговом отчёте.
- `skill-filesystem` и `agent-instructions` были `enabled:false`, но **адресуемы**; 2026-12-23 владелец подтвердил включение, и оба включены штатным `plugin_manager set_plugin` (`application:"applied"`, `fiberPhase:"active"`, Config: `inactive` → `schema`). Перезапуск не потребовался. Резервная копия — `tools/backups/dsh-profile-2026-12-23/`; изменён только профильный `cordis.patch.yml` (+2 override-записи), см. `PROGRESS.md`.
- `AGENTS.md` лежит в `C:\GameDev\ProjectRPG`; **в текущей сессии он не применяется**, пока cwd — `default-workspace`. `agent-instructions` теперь активен; после открытия ProjectRPG как новой рабочей области и первого запроса в новой сессии `AGENTS.md` загрузится автоматически (при первом запросе цепочка от cwd/корня проекта; `.git` нет → cwd). Фактическая загрузка в новой сессии будет видна после перехода; в текущей сессии — не проверялась. `skill-filesystem` активен; каталог `.dsh/skills` проекта станет локальным корнем Skills (пуст; игровые Skills пока не создавать).

*Все значения динамические (VRAM, RAM, свободный диск, GPU-загрузка) — это снимок на момент проверки. Ничего не устанавливалось.*
