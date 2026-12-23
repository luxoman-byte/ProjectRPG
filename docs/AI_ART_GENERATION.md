# ProjectRPG — локальная генерация художественных концептов

**Этап:** AI Art Generation Core 1.0, 2026-12-23. **Статус:** локальный адаптер и три тестовых концепта работоспособны; это инфраструктура и `CONCEPT`-черновики, **не разработка игры**. Игровой код и `project.godot` не создавались, изображения в Godot не импортировались, в `assets-source/` не переносились и владельцем как художественное направление не утверждены.

## 1. Что разрешено и что установлено

Владелец разрешил локальную экспериментальную генерацию концептов с одной конкретной моделью **Stable Diffusion XL Base 1.0** (Stability AI, `sd_xl_base_1.0.safetensors`, CreativeML Open RAIL++-M), существующим ComfyUI Portable NVIDIA, локальным адаптером Harness↔ComfyUI, тремя тестовыми изображениями и двумя новыми Skills.

**Не разрешено/не выполнялось:** Refiner, отдельные VAE, LoRA, ControlNet, IP-Adapter, другие checkpoints, сторонние Custom Nodes, diffusers-каталог/остальные файлы репозитория модели, дополнительные Python-пакеты, платные/облачные API, внешняя передача изображений/документов, установка других программ, изменение DSH/Python DSH/ProjectAeria/References, игровая разработка/Godot.

Фактически использованы:

| Компонент | Путь/состояние |
|---|---|
| ComfyUI Windows Portable NVIDIA 0.49.0 | `C:\GameDev\Tools\ComfyUI\`; собственный Python 3.13.14, PyTorch 2.14.1+cu130, CUDA runtime 13.0, RTX 3060 Ti 8 GiB |
| Модель | `C:\GameDev\Tools\ComfyUI\ComfyUI\models\checkpoints\sd_xl_base_1.0.safetensors`; 6 938 078 334 байт; SHA-256 `31e35c80fc4829d14f90153f4c74cd59c90b779f6afe05a74cd6120b893f7e5b`; ревизия `462165984030d82259a11f4367a4eed129e94a7b`; вне Git |
| Паспорт/лицензия | [docs/models/SDXL_BASE_1_0.md](models/SDXL_BASE_1_0.md); полные официальные тексты — `tools/verification/` |
| Запуск/проверка ComfyUI | `tools/Start_ComfyUI.bat`, `tools/Check_ComfyUI.ps1` (существующие; последняя проверка обновлена только в пояснительном выводе после резервной копии) |
| Адаптер | `tools/art/comfy_client.py`, `tools/art/generate_image.py`, `tools/art/check_generation.py` — только стандартная библиотека Python |
| Конфиги | `tools/art/config/models.json`, `tools/art/config/presets.json` |
| Утверждённый workflow | `tools/art/workflows/sdxl_text_to_image.json`, SHA-256 `e1782e2a4e3be1a1101e70f9bfc89e85a23a25e74181da1eaf68018bf3b07875` |
| Черновые результаты | `generated/{characters,environments,icons,tests,reports}/` — игнорируются Git |

## 2. Как работает адаптер

```text
Harness / tools\art\generate_image.py
   → проверка config/models.json + presets.json + утверждённого шаблона
   → GET /system_stats, /object_info, /queue на http://127.0.0.1:8188
   → подстановка разрешённых параметров в API-workflow
   → POST /prompt → prompt_id
   → ограниченное ожидание GET /history/{prompt_id} (execution_start → execution_success)
   → GET /view?filename=...&subfolder=...&type=output → байты PNG
   → проверка PNG/размеров → уникальное сохранение PNG + JSON в generated/<category>/
```

`comfy_client.py` — локальный HTTP-клиент только на фиксированный `http://127.0.0.1:8188`: отключает системные прокси и перенаправления, не принимает внешний базовый URL, ограничивает размер ответа, имеет timeout, различает connection/API/job/timeout ошибки, не удаляет и не прерывает задания. Он умеет health check, получать GPU/версии, `object_info`, список checkpoints, очередь, отправлять workflow, получать `prompt_id`, ждать ограниченное время, получать историю, извлекать выходной PNG через `/view` и считать SHA-256. Предусмотрен только разрешённый набор локальных путей; path traversal/внешние URL отклоняются.

`generate_image.py` принимает только параметры, а не произвольный код/шаблон. Он валидирует:

- approved-модель из `models.json`, формат/лимиты параметров, категории `characters/environments/icons/tests`;
- только шесть разрешённых классов узлов (два `CLIPTextEncode` — positive/negative), фактическое наличие checkpoint/sampler/scheduler через `/object_info`;
- `batch_size=1`, `denoise=1.0`, ширину/высоту 512–1280, кратность 64, площадь ≤1 050 000 px²; `steps=1…50`, `cfg=1.0…20.0`, seed 0…2^64−1; лимит длины prompt;
- уникальность имён (`O_EXCL`) и соответствие фактических PNG-размеров заданным.

По умолчанию preset `sdxl_base_concept_v1`: **SDXL Base 1.0, steps 25, cfg 6.5, sampler dpmpp_2m, scheduler karras, denoise 1.0, batch 1, PNG**. Проверенное наличие sampler/scheduler в текущей ComfyUI 0.49.0 — в `tools/verification/ai-art-test-results.json`.

`check_generation.py` — read-only предполётная проверка: ComfyUI/версии, NVIDIA CUDA-устройство (не CPU fallback), `/object_info` (720 узлов), наличие approved checkpoint, `dpmpp_2m`/`karras`, валидный шаблон, **пустая очередь**, наличие каталогов `generated/`. Он не отправляет workflow. Если очередь занята чужим заданием, возвращает код 4 и ничего не отправляет/не удаляет. Если сервис не запущен — код 3 и понятное сообщение; при неожиданном ответе/ошибке — код 1/2.

## 3. Проверенное использование

Требуется существующий Python с Pillow/NumPy для вспомогательной обработки/просмотра метрик; для самого адаптера достаточно стандартной библиотеки. Новые пакеты **не устанавливались**. В тестах использован уже имеющийся проектный runtime DSH как обычный интерпретатор наших скриптов; его файлы не изменялись (контрольные суммы — в `memory/PROGRESS.md`).

```powershell
$py = 'C:\Users\nikitos\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe'
& $py 'C:\GameDev\ProjectRPG\tools\art\check_generation.py'

# После запуска tools\Start_ComfyUI.bat и успешного check_generation.py:
& $py 'C:\GameDev\ProjectRPG\tools\art\generate_image.py' `
  --asset-id mage_concept_001 --category characters `
  --positive-prompt '<positive prompt>' --negative-prompt '<negative prompt>' `
  --width 768 --height 768 --seed 421001 --steps 25 --cfg 6.5 `
  --timeout 900 --poll-interval 0.5
```

Для сухой проверки без обращения к API добавь `--dry-run`. Параметры `--steps`, `--cfg` явно переданы в тестах; при отсутствии берутся из preset. Результат печатает `prompt_id`, уникальные `OUTPUT_PNG`/`OUTPUT_METADATA`, реальные секунды, VRAM-оценки и SHA-256. Имена и пути не перезаписываются.

**Остановка ComfyUI:** после проверок остановлен только процесс, запущенный нами через `tools\Start_ComfyUI.bat`; сверены executable/командная строка/родитель. Порт 8188 закрыт. Чужие процессы не завершались. Пользовательский запуск — `Start_ComfyUI.bat`; он сам не позволит вторую копию и не запускает обновления/модели.

## 4. Результаты и метаданные

Три реальных теста 2026-12-23: `mage_concept_001` (768×768, seed 421001, 13.036 с), `winter_town_concept_001` (1152×768, seed 421002, 14.639 с), `magic_skill_icon_001` (1024×1024, seed 421003, 16.862 с). Все три получили `execution_success`, PNG проверены SHA-256/форматом/размером, фактически открыты через `read_image`. Подробные метрики/оценки/недостатки — [AI_ART_TEST_RESULTS.md](AI_ART_TEST_RESULTS.md), машинное свидетельство — `tools/verification/ai-art-test-results.json`.

Рядом с каждым PNG лежит JSON. Обязательные ключи: `asset_id`, `category`, `status` (`CONCEPT`), `model`, `model_sha256`, `workflow`, `workflow_sha256`, `positive_prompt`, `negative_prompt`, `seed`, `steps`, `cfg`, `sampler`, `scheduler`, `width`, `height`, `generation_seconds`, `gpu`, `output_sha256`, `license_reference`, `created_at`. Дополнительно записываются `comfyui_prompt_id`, `instantiated_workflow_sha256`, модельная ревизия/лицензия, размер файла, время ожидания/завершения, VRAM-сэмплы и метод. Паролей, токенов, API-ключей и персональных данных там нет.

Уменьшенные иконки `128×128`, `96×96`, `64×64` созданы из PNG 1024×1024 равномерным LANCZOS (пропорции сохранены); у каждой есть PNG и JSON-метаданные производной с `derivative_of`, `output_sha256` варианта и датой. Они и три оригинала без растяжения включены в контактный лист `generated/tests/first_art_generation_preview.jpg` (JPG для просмотра; PNG-оригиналы не изменялись). Текстовый концепт-обзор — `generated/reports/AI_ART_VISUAL_REVIEW.md`.

## 5. Безопасность, лицензии и границы

- Модель загружена только с официального публичного репозитория Stability AI по закреплённой ревизии; размер/официальный LFS SHA-256 совпали, safetensors проверен до переименования `.part`→финальное имя. Файл лежит вне Git; `.gitignore` исключает `*.safetensors` и generated-черновики.
- CreativeML Open RAIL++-M разрешает использование/создание Output при соблюдении use-based restrictions; Licensor не заявляет прав на Output, но ответственность за использование и ограничения на пользователе. Commercial use outputs: по тексту лицензии не запрещено, но карточка Stability AI говорит об intended research purposes; текущее разрешение — экспериментальные концепты, не юридическая/коммерческая приёмка. Подробно — паспорт модели.
- Только localhost `127.0.0.1:8188`, запуск `--offline`. Никаких внешних API, аккаунтов, токенов, облачной авторизации, передачи изображений/документов/промптов наружу. MCP не подключался, сетевые настройки/брандмауэр/защита Windows не менялись.
- `IMAGE GENERATION TESTED = YES` только для трёх указанных локальных концептов с этой моделью/параметрами. Это **не** доказательство качества для массового производства, не утверждённый визуальный образец и не игровой рендер. Для продолжения тематического арт-производства нужно отдельное решение владельца; источники инструментов/моделей остаются ограниченными.

## 6. Связанные Skills

- `game-image-generation` (Skill 07) — управление концепт-генерацией: одобренные модели, prompt-шаблоны, параметры, метаданные, read_image, ограничение итераций, отделение CONCEPT от финального ресурса.
- `comfyui-workflows` (Skill 08) — проверенная эксплуатация локального ComfyUI/API/workflow, очередь, GPU/VRAM, диагностика, безопасная остановка только своего процесса.

Оба Skill установлены в `.dsh/skills/`, обнаружены штатным каталогом и безопасно загружены через `skill` tool в текущей сессии. Это не отменяет ограничений на новые модели/узлы/платные сервисы и не разрешает игровую разработку.
