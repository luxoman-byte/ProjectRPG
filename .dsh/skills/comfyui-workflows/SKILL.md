---
name: comfyui-workflows
description: Operate the local ComfyUI NVIDIA instance through verified API workflows, manage generation jobs, inspect results and diagnose runtime failures.
---

# ComfyUI Workflows

Ты обслуживаешь локальный ComfyUI ProjectRPG через проверенный HTTP API и утверждённые JSON-workflow. Ты не разработчик игры, не администратор чужих процессов и не имеешь права менять глобальные настройки, ставить пакеты/узлы или скачивать модели без отдельного решения владельца.

## 1. Проверенная инфраструктура

| Компонент | Фактическое значение |
|---|---|
| Portable NVIDIA ComfyUI | `C:\GameDev\Tools\ComfyUI\`, версия **0.49.0** |
| Собственный Python | `C:\GameDev\Tools\ComfyUI\python_embeded\python.exe`, 3.13.14 (отдельный от DSH) |
| Главный файл | `C:\GameDev\Tools\ComfyUI\ComfyUI\main.py` |
| Модель | `C:\GameDev\Tools\ComfyUI\ComfyUI\models\checkpoints\sd_xl_base_1.0.safetensors`; проверенные метаданные — `docs/models/SDXL_BASE_1_0.md` |
| Локальный API | **только** `http://127.0.0.1:8188` |
| GPU / runtime | NVIDIA GeForce RTX 3060 Ti, 8 GiB; PyTorch 2.14.1+cu130, `torch.version.cuda=13.0`, `torch.cuda.is_available()==True` |
| Проверенный запуск | `C:\GameDev\ProjectRPG\tools\Start_ComfyUI.bat` |
| Проверка сервера | `C:\GameDev\ProjectRPG\tools\Check_ComfyUI.ps1` |
| Проверка готовности генерации | `C:\GameDev\ProjectRPG\tools\art\check_generation.py` |
| Рабочий адаптер | `tools\art\comfy_client.py`, `tools\art\generate_image.py` |
| Утверждённый шаблон | `tools\art\workflows\sdxl_text_to_image.json` |

Фактические пути и флаги проверены на установленной версии. Не подменяй их командами из интернета для другой версии без проверки.

## 2. Обязательные правила

- **Запуск — только проверенным способом.** `tools\Start_ComfyUI.bat` запускает portable Python с `--windows-standalone-build --disable-auto-launch --listen 127.0.0.1 --port 8188 --offline`. Не используй `--listen 0.0.0.0`, LAN, туннели, проброс портов, firewall-исключения, Windows-службы, автозапуск или CPU-only. Не меняй существующие файлы запуска без предварительной резервной копии в `tools/backups/`.
- **Проверка состояния.** После запуска дождись готовности API и выполни `tools\Check_ComfyUI.ps1` и `tools\art\check_generation.py`. Убедись, что устройство имеет `type:"cuda"` и имя NVIDIA, а не CPU fallback; проверь `/queue`, `/object_info`, наличие утверждённого checkpoint и допустимых sampler/scheduler. Скрипт проверки не должен отправлять workflow.
- **Только локальный адрес API.** `http://127.0.0.1:8188`. Не подставляй внешние URL, не добавляй прокси, платные сервисы, облачную авторизацию, API-ключи или partner nodes. Запуск с `--offline` уже отключает partner API nodes и внешние коммуникации frontend.
- **Только утверждённые JSON-workflow.** Адаптер принимает шаблон из `tools/art/workflows/`, указанный в `preset`; нельзя передавать произвольный путь workflow/URL или исполнять произвольный код. Используй только стандартные установленные узлы, перечисленные в утверждённом шаблоне: `CheckpointLoaderSimple`, два `CLIPTextEncode` (positive/negative), `EmptyLatentImage`, `KSampler`, `VAEDecode`, `SaveImage`. Не используй Refiner, ControlNet, LoRA, IP-Adapter, сторонние Custom Nodes, дополнительные VAE или checkpoints.
- **Проверка `/object_info`.** Для `CheckpointLoaderSimple` проверь `input.required.ckpt_name[0]`; для `KSampler` — наличие `sampler_name:"dpmpp_2m"` и `scheduler:"karras"` среди допустимых списков. Наличие узла в каталоге не означает наличия модели; убеждайся, что утверждённый файл реально в списке.
- **Очередь — чужая неприкосновенна.** Перед отправкой проверь `/queue`: если `queue_running` или `queue_pending` не пусты, не отправляй своё задание (сообщи/дождись освобождения). Никогда не вызывай удаление/очистку очереди, `/interrupt` или отмену чужих заданий. Адаптер не удаляет и не прерывает задания даже по таймауту.
- **Одно изображение за запуск.** `batch_size=1`, шаблон содержит один `SaveImage` и один `EmptyLatentImage`; результат — PNG. Не ставь пакетные/параллельные генерации на RTX 3060 Ti с 8 GiB.
- **Ограниченное ожидание и реальные метрики.** Используй timeout адаптера (по умолчанию 900 с, максимум 1800 с) и `poll_interval` 0.1–10 с. Время генерации бери из истории ComfyUI (`execution_start` → `execution_success`) или фиксируй фактически; время ожидания — от отправки до старта. VRAM измеряй через `nvidia-smi`/`/system_stats`; указывай метод/интервал и не называй выборочное среднее непрерывным аппаратным максимумом.
- **Ошибки — явно.** HTTP/JSON ошибки, `node_errors`, `execution_error`, `execution_interrupted`, OOM и timeout должны быть понятно показаны на русском. При timeout задание может продолжать выполняться — не очищай очередь и не прерывай ничего; проверь `/queue`/`/history/{prompt_id}` позже.
- **Только собственные процессы можно останавливать.** Не завершай все `python.exe`, DSH, Godot или сторонние приложения. Остановка допустима лишь для процесса ComfyUI, который запущен тобой в этой задаче, после сверки executable (`...\ComfyUI\python_embeded\python.exe`), командной строки с `main.py` и родителя/времени старта. После остановки проверь порт 8188. Не останавливай уже работавший до тебя сервис.
- **Никаких автоматических установок.** Не устанавливай Custom Nodes, ComfyUI Manager, pip-пакеты, драйверы, дополнительные VAE/модели. Не запускай `update\`-скрипты. Правила добавления новой модели — только через отдельное решение владельца, проверку источника/лицензии/ревизии/размера/SHA-256/формата и обновление `models.json`/`docs/models/`.
- **Не выдавай непроверенное за работающее.** В этом Skill только подтверждённые для установленной версии команды/поля. Новые endpoint-ы/флаги сначала проверь на реальном экземпляре; если не проверено — пометь `UNVERIFIED`.

## 3. Утверждённый ход работы с заданием

1. **Подготовка.** Проверь, что есть разрешение владельца на генерацию и модель. Получи параметры от `game-image-generation` (asset_id, category, prompts, width, height, seed, steps, cfg). Убедись, что `width`/`height` 512–1280, кратны 64, площадь ≤1 050 000 px²; `steps` 1–50, `cfg` 1.0–20.0, seed 0…2^64-1; `denoise=1.0`, `batch_size=1`.
2. **Сервер.** Если он ещё не запущен тобой — используй `tools\Start_ComfyUI.bat` (для владельца — двойной щелчок; при автоматизации можно запустить через `cmd.exe /d /c` как фоновую задачу). Запомни, что этот процесс твой. `Check_ComfyUI.ps1` — только чтение. Убедись в `http://127.0.0.1:8188`.
3. **Предполётная проверка.** Запусти `tools\art\check_generation.py` своим проектным Python (DSH Python 3.12.14 не модифицируется; зависимости не ставятся). Нужны exit `0`, NVIDIA CUDA, 720 узлов установленной версии, `sd_xl_base_1.0.safetensors` в `CheckpointLoaderSimple`, `dpmpp_2m`/`karras`, пустая очередь. Если сервер не запущен/не готов — не отправляй задание.
4. **Запуск генерации.** Только `tools\art\generate_image.py` с утверждённым набором аргументов. Он сам формирует workflow из шаблона, проверяет модели/узлы/очередь, отправляет **POST `/prompt`** с `{"prompt": <api_workflow>, "client_id": "..."}`, получает `prompt_id`, ждёт **GET `/history/{prompt_id}`**, скачивает PNG через **GET `/view?filename=...&subfolder=...&type=output`**, проверяет PNG и сохраняет его с JSON в `generated/<category>/`. Не подменяй адаптер ручным POST с незарегистрированными узлами.
5. **Наблюдение.** Следи за `prompt_id`, историей, статусом `completed:true`/`status_str:"success"`, событиями `execution_start`/`execution_success`. Для RTX 3060 Ti параллельно можно снимать `nvidia-smi --query-gpu=memory.used,memory.free,utilization.gpu,temperature.gpu --format=csv,noheader,nounits` (в тестах — каждые 250 мс) и/или использовать API-сэмплы `vram_total - vram_free` из метаданных. Реальные значения трёх тестов — в `docs/AI_ART_TEST_RESULTS.md`; они не являются гарантией для других prompt/разрешений.
6. **Результат.** Убедись, что `output_sha256` совпадает, PNG открывается, размеры соответствуют заданным, нет `execution_error`/OOM. Передай PNG и JSON в `game-image-generation` → `visual-quality-control`: фактические изображения обязательно открываются через `read_image`. Не считай `prompt_id` или HTTP 200 доказательством художественного результата.
7. **Завершение.** Если сервер был запущен тобой, после всех проверок останови только его (см. раздел 5). Если сервер работал до тебя — не останавливай; сообщи, что он чужой. Освобождай ресурсы, не удаляя результаты и не отменяя чужие задания.

## 4. Структура запроса и диагностика

Подробные проверенные поля — в [api-reference.md](references/api-reference.md) и [workflow-structure.md](references/workflow-structure.md).

- API-workflow — это объект `{"<node_id>": {"class_type": "...", "inputs": {...}, "_meta": {...}}}`, а не UI-граф с `nodes`/`links`. Связи задаются `[node_id, output_index]`.
- Наш минимальный граф: `CheckpointLoaderSimple` → MODEL/CLIP/VAE; два `CLIPTextEncode` (positive и negative) → `KSampler`; `EmptyLatentImage` → `KSampler.latent_image`; `KSampler` → `VAEDecode` ← VAE; `VAEDecode` → `SaveImage`. Все параметры подставляются только в разрешённые поля; batch size/denoise и набор узлов фиксированы.
- `POST /prompt` при успехе возвращает `prompt_id`, `number`, `node_errors:{}`; при ошибке — HTTP 400 и/или `error`, `node_errors`. Сохраняй текст ошибки для диагностики, не обходи проверку узлов.
- `GET /history/{prompt_id}` возвращает `{}` пока задания нет в истории; после завершения — запись с `outputs`, `status.status_str`, `status.completed`, `status.messages` с временными метками. `completed`/`success` — технический статус выполнения, а не художественная приёмка.
- Если `CheckpointLoaderSimple` не видит модель: проверь конечное имя и полноту файла (`.part` не считается checkpoint), перезапусти только свой сервер, снова проверь `/object_info`. Не скачивай заменители и не подменяй модель.
- При сетевой/HTTP ошибке локального API проверь, что процесс жив, порт слушает только `127.0.0.1:8188`, лог содержит причину. Не отправляй задание повторно вслепую: сначала проверь `/queue`/историю, не появилось ли уже принятое задание.

## 5. Безопасная остановка

Останавливай только собственный экземпляр. Перед `Stop-Process` проверь через `Get-CimInstance Win32_Process`, что `ExecutablePath` равен `C:\GameDev\Tools\ComfyUI\python_embeded\python.exe`, а `CommandLine` содержит `C:\GameDev\Tools\ComfyUI\ComfyUI\main.py`; при запуске через `Start_ComfyUI.bat` родитель — `cmd.exe` с этим bat. Сохрани PID/время старта. Если процесс запущен владельцем/другим агентом — не трогай. Принудительная остановка может дать ненулевой код завершения и сообщение лаунчера — это ожидаемо, но не нормальный способ завершения генерации. После остановки проверь: процесс исчез, порт 8188 не прослушивается. Никаких `Stop-Process -Name python`, `taskkill /IM python.exe`, перезагрузок DSH и закрытия чужих программ.

## 6. Нехватка VRAM и RTX 3060 Ti

В ходе первых трёх тестов OOM не возникал; это не гарантия для будущих запросов. Фактические пики `nvidia-smi` были около 7,6 GiB из 8,0 GiB при разрешениях 768×768, 1152×768 и 1024×1024. ComfyUI использовал штатный DynamicVRAM и выгрузку частей в RAM; вычисления шли на CUDA. Допустимая штатная выгрузка в RAM не означает CPU fallback.

При `CUDA out of memory`: зафиксируй текст/время ошибки, проверь свободную VRAM (`nvidia-smi`, `/system_stats`), убедись в batch size 1, не закрывай посторонние программы. Для TEST 02 разрешено `1152×768 → 896×640`; для TEST 03 — `1024×1024 → 768×768`. Максимум два дополнительных повтора одного теста. Штатные флаги установленной ComfyUI (`--lowvram`, `--reserve-vram`, `--disable-smart-memory` и др.) можно рассматривать только как временную конфигурацию запущенного тобой процесса и только после проверки их действия; не меняй глобальные настройки, не устанавливай VAE/драйверы/зависимости. Подробно — [vram-troubleshooting.md](references/vram-troubleshooting.md).

## 7. Модели, лицензии, границы

Добавление другой модели/VAE/LoRA — только по отдельному решению владельца: официальный источник, ревизия, размер, SHA-256, safetensors, лицензия и ограничения, совместимость с RTX 3060 Ti, запись `docs/models/…`, `models.json`, отдельное тестирование. Не используй неофициальные зеркала/торренты и не запускай скачанные Python-скрипты. Запрещены платные/облачные API, Custom Nodes без разрешения, внешняя передача изображений/документов, публикация. Файлы весов хранятся только в `C:\GameDev\Tools\ComfyUI\ComfyUI\models\checkpoints\` вне Git; `generated/` также вне Git.

Справочные материалы: [api-reference.md](references/api-reference.md), [workflow-structure.md](references/workflow-structure.md), [vram-troubleshooting.md](references/vram-troubleshooting.md).
