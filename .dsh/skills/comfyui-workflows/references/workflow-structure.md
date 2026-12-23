# Структура утверждённого workflow ProjectRPG

**Файл:** `tools/art/workflows/sdxl_text_to_image.json`. **Формат:** ComfyUI API prompt (словарь ID узлов → объект узла). Это минимальный SDXL Base 1.0 Text-to-Image; только стандартные узлы установленной ComfyUI 0.49.0. Фактический SHA-256 шаблона: `e1782e2a4e3be1a1101e70f9bfc89e85a23a25e74181da1eaf68018bf3b07875`.

## 1. Граф и поля

| ID | `class_type` | `inputs` (после подстановки) | Источник/назначение |
|---|---|---|---|
| `4` | `CheckpointLoaderSimple` | `ckpt_name: "sd_xl_base_1.0.safetensors"` | Загружает утверждённую SDXL Base 1.0: outputs `MODEL`=0, `CLIP`=1, `VAE`=2 |
| `5` | `CLIPTextEncode` | `clip: ["4",1]`, `text: <positive prompt>` | Positive conditioning, output 0 |
| `6` | `CLIPTextEncode` | `clip: ["4",1]`, `text: <negative prompt>` | Negative conditioning, output 0 |
| `7` | `EmptyLatentImage` | `width: <int>`, `height: <int>`, `batch_size: 1` | Латентное полотно; output 0 |
| `3` | `KSampler` | `model:["4",0]`, `positive:["5",0]`, `negative:["6",0]`, `latent_image:["7",0]`, `seed:<int>`, `steps:<int>`, `cfg:<float>`, `sampler_name:"dpmpp_2m"`, `scheduler:"karras"`, `denoise:1.0` | Сэмплирование; output 0 LATENT |
| `8` | `VAEDecode` | `samples:["3",0]`, `vae:["4",2]` | Декодирование в IMAGE; output 0 |
| `9` | `SaveImage` | `images:["8",0]`, `filename_prefix:"ProjectRPG/<unique_run>"` | Сохраняет PNG в локальный output ComfyUI; возвращает images для истории |

Ссылка `[node_id, output_index]` использует **строковый ID** исходного узла. Значения-маркеры шаблона: `__POSITIVE_PROMPT__`, `__NEGATIVE_PROMPT__`, `__WIDTH__`, `__HEIGHT__`, `__SEED__`, `__STEPS__`, `__CFG__`, `__SAMPLER_NAME__`, `__SCHEDULER__`, `__FILENAME_PREFIX__`. Адаптер рекурсивно заменяет **только точные строки-маркеры** на значения нужного типа; промпты не рекурсируются как шаблон. После подстановки проверяется, что маркеров не осталось.

## 2. Ограничения адаптера

- Шаблон выбирается только из `preset["workflow"]` и обязан находиться в `tools/art/workflows/`; CLI не принимает произвольный путь workflow. Набор классов — ровно шесть разрешённых, причём `CLIPTextEncode` ровно два (positive/negative) и по одному остальному.
- `CheckpointLoaderSimple.ckpt_name` обязан совпадать с `approved`-моделью из `models.json`; модель должна присутствовать в реальном списке `/object_info`.
- `batch_size` строго 1, `denoise` строго 1.0; `sampler_name`/`scheduler` берутся из preset и проверяются по `/object_info` (установленная версия поддерживает `dpmpp_2m` и `karras`).
- `width`,`height`: целые 512…1280, кратны 64, `width*height ≤ 1 050 000` px² (≈1,05 MP). `seed`: 0…2^64−1. `steps`: 1…50 (рабочие тесты 25), `cfg`: 1.0…20.0 (рабочие тесты 6.5). Параметры сверх лимитов отклоняются до API.
- `filename_prefix`: `ProjectRPG/<asset_id>_<UTC-timestamp>_<random>`; уникален для запуска. `SaveImage` создаёт подкаталог `output/ProjectRPG/`; исходник остаётся локальным и вне Git. Адаптер сохраняет проверенную копию PNG в `generated/<category>/` с собственным уникальным именем; повторная запись запрещена (`O_EXCL`).
- В `_meta` только человекочитаемые заголовки; ComfyUI исполняет `class_type` и `inputs`, не произвольный код. Никаких shell/URL/скриптовых узлов, Refiner, ControlNet, LoRA, IP-Adapter, сторонних Custom Nodes, отдельных VAE, дополнительных checkpoints.

## 3. Проверка перед отправкой

1. Локально проверяются JSON/типы/лимиты и рендерится экземпляр workflow (dry-run не обращается к API).
2. `check_generation.py` через `/object_info` проверяет наличие всех шести классов, утверждённой модели в `ckpt_name`, `dpmpp_2m` в sampler options, `karras` в scheduler options, `/queue` (пусто) и каталоги `generated/`.
3. `generate_image.py` перед отправкой повторяет runtime-проверку и только затем вызывает `POST /prompt`. При ошибке `error`/`node_errors` задание не считается принятым.
4. В `metadata.workflow` указывается относительный путь к **шаблону**, `metadata.workflow_sha256` — SHA-256 байтов шаблона; дополнительно `instantiated_workflow_sha256` — SHA-256 канонизированного JSON фактически отправленного экземпляра. Так можно отличить шаблон от конкретного запроса.

## 4. Как добавить/изменить workflow (в будущем, только с разрешения)

Не редактируй действующий шаблон под случайный эксперимент и не ослабляй whitelist. Новый/изменённый стандартный workflow должен быть отдельным проектируемым файлом в `tools/art/workflows/`, с явным решением владельца, проверкой каждого `class_type` в `/object_info` установленной версии, тестом на малом разрешении и фиксацией SHA-256 в документации/памяти. Никаких автоматических загрузок узлов/моделей. Непроверенный workflow не считается рабочим.
