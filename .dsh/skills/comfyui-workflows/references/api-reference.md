# Локальный API ComfyUI 0.49.0 — проверенная памятка

**Область.** Установленный ProjectRPG `ComfyUI Windows Portable NVIDIA 0.49.0`, адрес только `http://127.0.0.1:8188`. Ниже — реально использованные/проверенные на этой версии GET/POST поля. Не заменяй адрес внешним. Не вызывай управляющие/удаляющие методы `/queue` POST, `/interrupt`, `/free` и т. п. в рамках генерации.

## 1. Проверенные endpoints

| Метод и путь | Назначение | Ответ/поля, которые использует адаптер |
|---|---|---|
| `GET /system_stats` | health, версии, GPU/VRAM/RAM | 200 JSON: `system.comfyui_version`, `system.python_version`, `system.pytorch_version`, `system.embedded_python`, `system.deploy_environment`, `devices[]` с `name`, `type`, `index`, `vram_total`, `vram_free` |
| `GET /object_info` | каталог установленных узлов и их схем | 200 JSON, словарь `class_type → {input, output, ...}`; для `CheckpointLoaderSimple.input.required.ckpt_name[0]` — список доступных checkpoint; `KSampler.input.required.sampler_name[0]` и `.scheduler[0]` — допустимые значения |
| `GET /queue` | состояние очереди | 200 `{"queue_running":[...],"queue_pending":[...]}`; перед своим заданием оба списка должны быть пусты, если не согласовано ожидание |
| `POST /prompt` | постановка утверждённого API-workflow | тело `{"prompt": <api_workflow>, "client_id":"projectrpg-art-<uuid>"}`; 200 `{"prompt_id":"<uuid>","number":N,"node_errors":{}}`; 400 при ошибке: `error`, `node_errors` |
| `GET /history/{prompt_id}` | история конкретного задания | пока не готово — `{}`; после выполнения — `{prompt_id: {"prompt":..., "outputs":{"9":{"images":[{"filename":"...png","subfolder":"ProjectRPG","type":"output"}]}}, "status":{"status_str":"success|error","completed":true|false,"messages":[["execution_start",{"timestamp":...}], ...]}, ...}}` |
| `GET /view?filename=<name>&subfolder=<subfolder>&type=output` | получить выходной PNG из output-области ComfyUI | 200 байты PNG; адаптер проверяет сигнатуру и IHDR-размер. `type` только `output`, имя `.png`, без path traversal |

Проверенные примеры: `/system_stats` вернул ComfyUI `0.49.0`, Python `3.13.14…`, PyTorch `2.14.1+cu130`, device `cuda:0 NVIDIA GeForce RTX 3060 Ti : cudaMallocAsync`; `/object_info` — 720 узлов; начальный `/queue` — `queue_running:[]`, `queue_pending:[]`.

## 2. Формат запроса `/prompt`

Официальный пример установленной версии (`ComfyUI\script_examples\basic_api_example.py`) отправляет JSON вида `{"prompt": prompt}`. Адаптер ProjectRPG добавляет только безопасный случайный `client_id` для группировки своего задания; никаких API-ключей/extra_data/partner nodes нет. Workflow — объект по ID узлов; каждый узел содержит `class_type`, `inputs`, необязательный `_meta`. Не путать с UI-форматом `nodes`/`links`.

Пример успешного ответа нашего запуска:

```json
{
  "prompt_id": "1535d5b2-9e21-4115-a6f7-5a7534d1bb52",
  "number": 1,
  "node_errors": {}
}
```

`node_errors` должен быть пустым; при непустом/поле `error` адаптер выбрасывает ошибку и не считает задание принятым. В истории `outputs` содержит только узлы фактического вывода; наш `SaveImage` имеет ID `"9"` и возвращает один PNG при `batch_size=1`.

## 3. История, время и статусы

После выполнения история задания содержит `status.status_str` (`"success"`/`"error"`), `status.completed` и `status.messages`. В сообщениях есть `timestamp` в миллисекундах Unix. В реальных прогонах:

- старт — событие `execution_start` с `prompt_id` и `timestamp`;
- завершение — `execution_success` с `timestamp`;
- при сбое — `execution_error` с `exception_message`/`exception_type`; при прерывании — `execution_interrupted`.

Адаптер вычисляет `generation_seconds = (execution_success.timestamp − execution_start.timestamp)/1000`. Время ожидания — от локальной отправки до старта (в тестах ~0.002 с). Фактическая история хранится только ограниченное время/в памяти сервера, поэтому метаданные и доказательства сохраняются сразу.

## 4. `/view` и безопасное сохранение

Адаптер берёт `filename`, `subfolder` из `outputs[node_id].images[]` конкретного `prompt_id`, допустимы только `type=="output"` и `.png`. Он передаёт их через `urlencode` в фиксированный `/view`, получает байты; проверяет PNG signature `89 50 4E 47 0D 0A 1A 0A` и IHDR. В `read_image` DSH файл может отображаться как нормализованный preview JPEG — это не меняет исходный PNG; размер/формат оригинала проверяются Pillow/структурой файла.

## 5. Ошибки и границы

- **ComfyUI недоступен:** `URLError`/timeout → `ComfyConnectionError`: проверь запуск `tools\Start_ComfyUI.bat`, процесс и `127.0.0.1:8188`. Не запускай второй экземпляр, если первый уже отвечает.
- **HTTP/JSON ошибка:** сохраняй код и первые байты тела (обрезанные, без секретов), проверь `error`/`node_errors`. Не обходи валидацию workflow.
- **OOM/ошибка выполнения:** смотри `status.messages` (`execution_error.exception_message`), лог запущенного тобой сервера. Не удаляй чужие задания.
- **Timeout:** адаптер не удаляет и не прерывает задание, пишет `prompt_id`; проверь `/queue` и `/history/{prompt_id}` позже. Не отправляй дубликат вслепую.
- **Внешние API:** не разрешены. `--offline` отключает partner nodes; отсутствие регистрации/ключей ожидаемо.
- Проверенные факты относятся к `0.49.0`. Для другой версии сначала проверь схемы `/object_info` и реальное поведение; не выдавай предположение за факт.
