# File Ownership Policy

Политика действует для любой задачи, выполняемой несколькими исполнителями в ProjectRPG. Общее рабочее дерево — не автоматическая изоляция. Coordinator отвечает за то, чтобы каждый путь имел ровно одного пишущего владельца.

## 1. Обязательные правила

- **Every delegated development task must define an explicit file ownership scope.**
- **Two implementation agents must not modify the same files simultaneously.**
- **Shared integration files are owned by the primary coordinator unless explicitly assigned otherwise.**
- **Subagents may propose changes outside their assigned scope but must not apply them without reassignment.**
- **Prefer separate modules.**
- **Define shared interfaces before implementation.**
- **Do not perform large unrelated refactoring.**
- **Do not modify owner-approved requirements.**
- **Do not modify global settings.**
- **Do not change model licenses, generation budgets or financial constraints.**
- **Do not allow simultaneous Git commits, branch switching or repository cleanup by multiple agents.**
- **By default only the coordinator creates commits.**
- **Subagents provide changed file lists, diff summaries and verification evidence.**
- **The coordinator must check integrated behavior after accepting their work.**
- **Treat subagents as independent workers sharing a project, not automatically isolated Git worktrees.**
- **Never assume isolation without verifying it.**

## 2. Как назначать владение

Для каждой delegated task в контракте (см. [team-task-contract.md](team-task-contract.md)) указываются:

| Поле | Содержание | Пример |
|---|---|---|
| `OWNED FILES` | точные новые/изменяемые пути или непересекающиеся glob-области; только они доступны для записи | `tools/art/foo.py`, `tests/test_foo.py` |
| `READ-ONLY FILES` | что можно читать как контекст, но нельзя менять | `AGENTS.md`, `memory/APPROVED_REQUIREMENTS.md`, чужие модули, `generated/...` |
| `OUTPUT` | артефакты/отчёт, которые агент обязан вернуть | код в owned-файлах, JSON-отчёт, список diff |
| `DEPENDENCIES` | от чего зависит работа | «сначала coordinator фиксирует интерфейс foo(input)->dict» |

**Пример разделения:** Agent A владеет только `src/studio/parser.py` и `tests/test_parser.py`; Agent B — `src/studio/renderer.py` и `tests/test_renderer.py`; coordinator владеет `src/studio/__init__.py`, `AGENTS.md`, `memory/*`, `docs/*`. Если нужен новый общий тип, coordinator сначала создаёт/фиксирует минимальный интерфейс или явно назначает владельца. Нельзя, чтобы A и B одновременно дописывали один `__init__.py`.

**Новые файлы автора ролей:** каждому author-субагенту разрешены только конкретные новые файлы `references/roles/...`; существующий `SKILL.md`, политики, AGENTS, memory и код остаются у coordinator. Агент не может «заодно поправить» чужой файл.

## 3. Интерфейсы и минимизация конфликтов

1. До параллельной реализации coordinator определяет границу модулей и минимальный контракт между ними: имена функций/классов/CLI/формат JSON/размер изображения/статусы. Если интерфейс ещё не определён — соответствующая зависимая задача находится в `WAITING`, а не запускается наугад.
2. Предпочитай небольшие отдельные модули/документы с одной ответственностью вместо одновременного редактирования большого общего файла. Для конфликтных участков — последовательное выполнение или единственный владелец.
3. Разрешённый рефакторинг — только необходимый для задачи. Крупные переименования/перемещения/реформат чужих файлов запрещены без явного решения владельца.
4. Субагент, которому по смыслу нужна правка вне scope, **не применяет её**: возвращает coordinator предложение (путь, зачем, рекомендуемый diff) и ждёт переназначения/интеграции. Отчёт субагента — не разрешение на запись.
5. Общие интеграционные точки по умолчанию принадлежат coordinator: `AGENTS.md`, `.dsh/skills/game-director/SKILL.md`, `memory/*`, корневые конфиги/манифесты, общий `docs`-индекс, `.gitignore`, Git index. Явное исключение должно быть записано в OWNED FILES.
6. Нельзя одновременно запускать `git add/commit/checkout/switch/reset/clean`, менять `.gitattributes` или общие lock-файлы силами нескольких исполнителей. В ProjectRPG запрещены `git reset --hard`, `git clean`, подключение remote; даже coordinator их не использует.

## 4. Git, worktree и изоляция

- Субагенты работают в той же файловой системе проекта. **Наличие отдельных Git worktrees не предполагается.** Если runtime не предоставил отдельный worktree, агент видит и может изменить общие файлы; ограничение обеспечивается политикой/tool grants/проверкой диффа, а не воображаемой песочницей.
- Если будущая задача действительно требует worktree/отдельной ветки, coordinator сначала письменно проверяет механизм, создаёт изоляцию (если разрешено), назначает только одного владельца каждой ветки и порядок интеграции. Иначе — не заявлять об изоляции.
- По умолчанию только coordinator делает окончательный `git add`/`commit` и отчёт владельцу. Субагент не коммитит, не меняет ветку, не удаляет файлы, не переписывает историю.
- После получения работы каждого агента coordinator смотрит `git diff`, перечень новых файлов, отсутствие выхода за scope, отсутствие секретов/черновиков/весов, затем запускает интеграционные проверки.

## 5. Что субагент обязан вернуть

1. Фактический статус (`DONE`, `NEEDS_REVISION`, `BLOCKED` и т. п.) и выполненные задачи.
2. Список созданных/изменённых файлов (точные пути) и краткое summary изменений.
3. Команды/проверки и результаты; для изображений — какие реально открыты через `read_image`, какие размеры/метрики получены.
4. Всё, что не сделано/не проверено, ограничения и предложения вне owned-scope.
5. Подтверждение, что не было рекурсивного делегирования, установки пакетов, Git-коммитов или иных запрещённых действий.
6. Если менялись байты общего документа — актуальный SHA-256/чёткое указание версии; coordinator проверяет, что никто не перезаписал его параллельно.

## 6. Ответственность coordinator после интеграции

- Проверить принадлежность каждого diff ожидаемому владельцу и отсутствие пересечений.
- Прочитать и оценить содержание, а не только `exit code`. Тесты/валидаторы запускаются уже по интегрированному состоянию.
- Если два результата противоречат друг другу или интерфейсам — решить в пользу утверждённых требований, при необходимости переделегировать одной стороне после освобождения файла.
- Обновить общие интеграционные документы и память самостоятельно. Не перекладывать коммит/память на субагента.
- Сообщить владельцу, какие файлы действительно изменены кем (в крупной задаче), что проверено независимо и что осталось.
