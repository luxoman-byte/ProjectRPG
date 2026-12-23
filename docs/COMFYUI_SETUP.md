# ProjectRPG — локальная установка ComfyUI Portable NVIDIA

**Статус:** установка — Game Development Infrastructure 1.0; **актуальное дополнение** — AI Art Generation Core 1.0, проверено 2026-12-23. Установлена официальная портативная сборка ComfyUI 0.49.0; локальный API и NVIDIA GPU подтверждены. В рамках следующего этапа по отдельному решению владельца установлена одна модель SDXL Base 1.0 и **реально проверена локальная генерация трёх концептов**. См. [AI_ART_GENERATION.md](AI_ART_GENERATION.md), [AI_ART_TEST_RESULTS.md](AI_ART_TEST_RESULTS.md), [models/SDXL_BASE_1_0.md](models/SDXL_BASE_1_0.md). Игровой проект не создавался.

> **Историческая часть ниже о Infrastructure 1.0.** Фразы «модели не скачивались / генерация не проверялась» в разделах 1–5 относятся к состоянию до AI Art Generation Core 1.0 и сохранены как журнал предыдущего этапа. Актуально: установлена ровно одна SDXL Base 1.0, генерация работает через `tools/art/*`, тесты завершены; дополнительные модели/VAE/LoRA/узлы по-прежнему не устанавливались.

## 1. Установленный выпуск и происхождение

| Параметр | Проверенное значение |
|---|---|
| Программа | ComfyUI Windows Portable NVIDIA |
| Версия | **0.49.0** (официальный стабильный релиз GitHub) |
| Официальная инструкция | <https://docs.comfy.org/installation/comfyui_portable_windows> — «Standard portable for Nvidia GPUs», CUDA 13.0 / Python 3.13, для современных NVIDIA RTX |
| Официальный репозиторий / релиз | <https://github.com/Comfy-Org/ComfyUI> / <https://github.com/Comfy-Org/ComfyUI/releases/tag/v0.49.0> |
| Точный официальный URL архива | <https://github.com/Comfy-Org/ComfyUI/releases/download/v0.49.0/ComfyUI_windows_portable_nvidia.7z> |
| Архив | `ComfyUI_windows_portable_nvidia.7z`, **2 061 674 932 байт** (≈1,92 GiB) |
| Официальный digest GitHub | `sha256:e9b0c0ca2cb171082f814489e106e377aaa20034aa3a9acb3ffd32667e95405d` |
| Локальная проверка SHA-256 | `e9b0c0ca2cb171082f814489e106e377aaa20034aa3a9acb3ffd32667e95405d` — **совпал с официальным digest**, не является подменой официальной проверки локальным хешем |
| Целостность архива | `7z t` — `Everything is Ok`; распакован существующим 7-Zip 26.06 (x64) |
| Скачанный архив | `C:\GameDev\Tools\Downloads\ComfyUI_windows_portable_nvidia.7z` (оставлен для восстановления/повторной проверки) |
| Фактическое место установки | `C:\GameDev\Tools\ComfyUI\` — содержимое официального корневого каталога архива поднято на один уровень, чтобы launcher находился непосредственно здесь |
| Размер после первого запуска | **65 862 файла, 4 624 016 296 байт (≈4,306 GiB)**; включает служебные файлы, созданные при обычном первом запуске |

Выбрана сборка **NVIDIA standard**, а не AMD/Intel/CPU/ARM64 и не legacy `nvidia_cu126`: видеокарта RTX 3060 Ti относится к современным RTX (Ampere), официальная документация рекомендует standard CUDA 13.0 для таких GPU. Драйвер 621.47 и фактическая загрузка сообщают CUDA UMD 13.5; PyTorch-сборка содержит CUDA runtime 13.0 и успешно инициализировала GPU. Системный CUDA Toolkit не устанавливался.

**Лимит загрузки:** Git archive 69 576 064 байт + ComfyUI archive 2 061 674 932 байт = **2 131 250 996 байт (≈1,985 GiB)** — в пределах разрешённых 10 GB. Другие дистрибутивы, модели и обновления не скачивались.

## 2. Структура установки

Официальный корень после распаковки:

```text
C:\GameDev\Tools\ComfyUI\
├── python_embeded\python.exe       — собственный Python сборки
├── ComfyUI\main.py                 — точка входа ComfyUI
├── run_nvidia_gpu.bat              — официальный NVIDIA launcher (не изменялся)
├── advanced\                       — официальные доп. launchers, включая --offline и CPU-only
├── update\                         — НЕ запускались; обновления не выполнялись
├── README_VERY_IMPORTANT.txt
└── ComfyUI\
    ├── models\checkpoints\         — существует; только PUT-маркер, весов нет
    ├── models\loras\               — существует; только PUT-маркер, весов нет
    ├── models\vae\                 — существует; только PUT-маркер, основных VAE нет
    ├── models\vae_approx\          — входит в официальный архив: 6 маленьких approx VAE для превью
    ├── input\                      — существует; в сборке есть example.png
    ├── output\                     — существует; после smoke-теста только штатный маркер
    └── custom_nodes\               — встроенные websocket_image_save.py и пример; сторонних узлов нет
```

`ComfyUI\models\vae_approx\` содержит поставляемые официальной сборкой служебные `taef1_decoder.safetensors`, `taef1_encoder.safetensors`, `taesdxl_decoder.safetensors`, `taesdxl_encoder.safetensors`, `taesd_decoder.safetensors`, `taesd_encoder.safetensors` (примерно по 2,4–2,5 МБ; всего ≈14,8 МБ). Это вспомогательные approx-автоэнкодеры предпросмотра, а не скачанные модели генерации. **Checkpoints, LoRA, основные VAE, модели генерации не загружались и не устанавливались.** ComfyUI Manager и сторонние Custom Nodes не устанавливались; официальные update-скрипты и `pip install` не запускались.

## 3. Собственное окружение ComfyUI и GPU

Проверка выполнена **встроенным Python ComfyUI** с изоляцией от встроенного Python DSH:

```powershell
& 'C:\GameDev\Tools\ComfyUI\python_embeded\python.exe' -s -c "import sys, torch; print(sys.executable, torch.__version__, torch.version.cuda, torch.cuda.is_available(), torch.cuda.get_device_name(0))"
```

| Параметр | Фактический результат |
|---|---|
| Python portable | **3.13.14**, executable `C:\GameDev\Tools\ComfyUI\python_embeded\python.exe`, prefix/base_prefix — `python_embeded` ComfyUI |
| PyTorch | **2.14.1+cu130** (собственное окружение ComfyUI, не DSH) |
| CUDA runtime PyTorch | `torch.version.cuda` = **13.0**; cuDNN `92400` |
| `torch.cuda.is_available()` | **True** |
| CUDA-устройство | 1 × **NVIDIA GeForce RTX 3060 Ti**, capability 8.6 |
| VRAM всего | **8 589 410 304 байт ≈8191,5 MiB (8 GiB)** |
| VRAM свободно при проверке | **7 486 832 640 байт ≈7140,0 MiB** — динамическое значение |
| RAM системы | ≈31,93 GiB всего; свободно в live-проверке ≈19,8 GiB (динамически) |
| CPU fallback? | **Нет.** PyTorch CUDA доступна, сервер сообщает `type:"cuda"` и `cuda:0 NVIDIA GeForce RTX 3060 Ti : cudaMallocAsync` |

Дополнительно: `torchvision 0.29.1+cu130`, `torchaudio 2.11.0+cu130`; frontend `1.61.21`, workflow templates `0.11.135`. **Встроенный Python DSH 3.12.14 и его окружение не изменялись** (контрольные хеши — в `memory/PROGRESS.md`).

## 4. Запуск для владельца

**Обычный способ:** открыть `C:\GameDev\ProjectRPG\tools\Start_ComfyUI.bat` двойным щелчком. Ввод команд не требуется. Окно остаётся открытым, пока работает сервер; для остановки нажмите `Ctrl+C` или закройте именно это окно. Адрес интерфейса: <http://127.0.0.1:8188>.

Что делает [Start_ComfyUI.bat](../tools/Start_ComfyUI.bat):

1. Проверяет фактические пути встроенного Python и `main.py`; при отсутствии выводит понятную ошибку и ничего не скачивает.
2. Сначала спрашивает только локальный `GET /system_stats`. Если ComfyUI уже работает — сообщает адрес и **не запускает вторую копию**.
3. Если порт 8188 занят другим сервисом — сообщает конфликт и не завершает чужой процесс.
4. Запускает NVIDIA-сборку в текущем окне:

   ```text
   C:\GameDev\Tools\ComfyUI\python_embeded\python.exe -s C:\GameDev\Tools\ComfyUI\ComfyUI\main.py --windows-standalone-build --disable-auto-launch --listen 127.0.0.1 --port 8188 --offline
   ```

   `--windows-standalone-build` — режим официального NVIDIA launcher; `--listen 127.0.0.1 --port 8188` явно ограничивает доступ петлёй и предпочтительным портом; `--disable-auto-launch` не открывает браузер неожиданно; `--offline` — официальный флаг, ограничивающий сетевые коммуникации frontend и отключающий partner API nodes.
5. Не скачивает модели/обновления, не меняет глобальный PATH, брандмауэр, автозагрузку, службы Windows, реестр или PowerShell Execution Policy. Переменные окружения задаются только внутри процесса (`setlocal`).

**Проверка состояния:** [Check_ComfyUI.ps1](../tools/Check_ComfyUI.ps1) — только чтение, только фиксированные GET-запросы к `127.0.0.1:8188`:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\GameDev\ProjectRPG\tools\Check_ComfyUI.ps1"
```

Скрипт показывает версии ComfyUI/Python/PyTorch/frontend, NVIDIA CUDA-устройство, VRAM/RAM всего и свободно, доступность `/system_stats`, `/object_info`, `/queue`, число узлов и длину очереди. Коды выхода: `0` — сервис и NVIDIA CUDA здоровы; `1` — сервис недоступен; `2` — неожиданный ответ или нет NVIDIA CUDA. Он не отправляет workflow, не загружает модель для генерации, не меняет файлы/настройки и не меняет Execution Policy.

**Фактические smoke-тесты скриптов:**

- запуск из остановленного состояния через `Start_ComfyUI.bat` → локальный API готов, процесс Python — именно `C:\GameDev\Tools\ComfyUI\python_embeded\python.exe`, родитель — только созданный `cmd.exe` с этим bat; `Check_ComfyUI.ps1` → exit `0`, все проверки `[OK]`;
- повторный вызов `Start_ComfyUI.bat` при работающем сервисе → exit `0`, сообщение «уже работает», второй Python не появился (ровно 1 процесс);
- после остановки только этого процесса → порт 8188 закрыт, `Check_ComfyUI.ps1` → exit `1` и понятное сообщение «Сервис недоступен»;
- принудительная остановка процесса в тесте дала его ненулевой код завершения, поэтому лаунчер показал штатное сообщение об ошибке с кодом; это ожидаемое следствие остановки, не критическая ошибка запуска.

## 5. Локальный API: фактически проверено

Во время smoke-проверки сервер слушал **только `127.0.0.1:8188`** (не `0.0.0.0`, не LAN). Проверены только HTTP GET:

| Endpoint | Результат |
|---|---|
| `GET http://127.0.0.1:8188/system_stats` | **HTTP 200**, `application/json; charset=utf-8`; `system.comfyui_version:"0.49.0"`, `python_version:"3.13.14…"`, `pytorch_version:"2.14.1+cu130"`, `embedded_python:true`, `deploy_environment:"local-portable"`; devices: `[{"name":"cuda:0 NVIDIA GeForce RTX 3060 Ti : cudaMallocAsync","type":"cuda","index":0,"vram_total":8589410304,"vram_free":7486832640,...}]` |
| `GET /object_info` | **HTTP 200**, JSON; **720 узлов**, среди них базовые `KSampler`, `CheckpointLoaderSimple`, `CLIPTextEncode`, `VAEDecode`, `VAELoader` и др. Наличие узла в каталоге не означает наличия модели |
| `GET /queue` | **HTTP 200**, `{"queue_running": [], "queue_pending": []}` — очередь пуста, задания не отправлялись |

В логах запуска не найдено `ERROR/CRITICAL/Traceback/Exception`; были только штатные INFO и предупреждения upstream: на Windows ComfyUI принудительно включает single-GPU режим из-за известной проблемы NVIDIA (у нас одна GPU), настройки пользователя хранятся на сервере, multi-user не включён. Это не CPU fallback. После проверки **остановлен только запущенный нами процесс** ComfyUI; другие Python/DSH/Godot/сторонние процессы не завершались. Порт 8188 после завершения не прослушивается; автозагрузка/службы не создавались.

Сохранённые свидетельства проверки: `tools/verification/release-metadata-initial.json`, `tools/verification/system_stats.initial.json`, `tools/verification/api-live-probe.json`, `tools/verification/infrastructure-verification.json`; технические stdout/stderr smoke-запуска — `tools/verification/comfyui-startup-smoke.*.log` (логи игнорируются Git).

## 6. Ограничения и честный статус

- **8 GiB VRAM** — официальная NVIDIA-сборка работает; на AI Art Generation Core 1.0 SDXL Base 1.0 успешно сгенерировала три концепта (768×768, 1152×768, 1024×1024). `nvidia-smi` фиксировал пики около 7,6 GiB; OOM не было, но запас мал. Это не гарантия для других размеров/настроек.
- **Установленная модель:** ровно один `sd_xl_base_1.0.safetensors` 6 938 078 334 байт с проверенным SHA-256; LoRA, Refiner, сторонние Custom Nodes, отдельные VAE/другие checkpoints отсутствуют. Паспорт и ограничения — [models/SDXL_BASE_1_0.md](models/SDXL_BASE_1_0.md).
- **Генерация проверена:** 2026-12-23 получены три реальных PNG + метаданные, история ComfyUI сообщила success; изображения фактически просмотрены через `read_image`. Это черновые концепты `CONCEPT`, не готовая игра/финальные ресурсы; подробности/метрики — [AI_ART_TEST_RESULTS.md](AI_ART_TEST_RESULTS.md).
- **Сеть:** сам интерфейс/API не опубликованы в LAN; launch script использует `--offline`; никакие платные сервисы, облачная авторизация, MCP, туннели, проброс портов, правила брандмауэра и антивирусные исключения не настраивались. Не запускай `update\update_comfyui.bat` и не ставь Custom Nodes/зависимости без отдельного решения владельца.
- **Не удаляй и не перезаписывай установку вручную.** Для восстановления используй официальный архив в `C:\GameDev\Tools\Downloads\` с проверкой SHA-256; при проблеме сообщи точный код/текст ошибки. Порядок дальнейшей работы с моделями и лицензиями — в [GENERATION_PIPELINE.md](GENERATION_PIPELINE.md).
