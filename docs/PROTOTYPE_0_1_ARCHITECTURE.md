# ProjectRPG — Playable Prototype 0.1: архитектурный контракт

**Статус:** технический контракт для ограниченной реализации; не финальная архитектура MMORPG, не утверждение технологии или художественных ресурсов. Владелец разрешил ограниченный прототип на типизированном GDScript 4.8: 2D-рантайм с рисованной 2.5D-подачей, фиксированная камера, движение, масштаб героя, окружение B3, портал и настоящий HUD. Перспективный наклон 40–50° здесь не воспроизводится геометрически — только живописью и фиксированным zoom; это надо обозначать честно. Ресурсы `DRAFT_PROTOTYPE`/`CONCEPT` не становятся `APPROVED`.

## 1. Границы, корень и декомпозиция

- **Корень Godot-проекта:** `C:\GameDev\ProjectRPG\client` (`res://` = `client/`). Запуск: установленный `C:\GameDev\Tools\Godot\Godot_v4.8-stable_win64_console.exe` с `--path C:\GameDev\ProjectRPG\client`.
- **Канонические области:** сцены — `res://scenes/`, скрипты — `res://scripts/`, ресурсы — `res://prototype_assets/`, шейдеры — `res://shaders/`, тесты — `res://tests/`. Вне `client/` рантайм ничего не читает. `res://prototype_assets/` содержит только выбранные ресурсы и журнал `PROVENANCE.json`.
- **Вне объёма 0.1:** бой, сеть, инвентарь, косметические системы, сохранения, звук, реальный touch-контроллер, финальные анимации/UI/шрифты, новые генерации и загрузки. Уже существующие DRAFT/CONCEPT-ресурсы допустимы как явно временные.

| Модуль | Ответственность | Не владеет |
|---|---|---|
| `core` | сборка графа, порядок тика, маршрутизация ввода, конфиг, debug-команды | движением, камерной математикой, HUD-виджетами |
| `player` | `PlainPlayerState`, чистая логика скорости, `CharacterBody2D`, навигация по клику, выбор анимации, визуал | клавишами, `Camera2D`, HUD |
| `camera` | цель/лимиты/zoom/сглаживание и преобразования экран↔мир | позицией героя и физикой |
| `world` | фон, границы, препятствия, навигационная геометрия, точка спавна | вводом и отрисовкой HUD |
| `interactions` | близость портала, подсказка, запрос активации | прямым перемещением игрока и UI |
| `ui` | реальный Control-HUD, портрет/статусы/мини-карта/подсказки/справка; только чтение состояния | физикой, телепортом, чтением клавиш |
| `tests` | headless-проверки, сценарные фикстуры, съёмка через реальный рендерер | обходом публичных интерфейсов и скрытыми хаками |

Типизация: у новых скриптов явные типы параметров/возвратов/полей и сигналов, `class_name`; избегать `Variant` и `Dictionary` в межмодульных контрактах. Пространственные величины именуются `*_world`, `*_screen_logical`, `*_delta_seconds`.

## 2. Рекомендуемое дерево сцен

```text
GameRoot (Node)                         res://scenes/main.tscn
├─ World (PrototypeWorld : Node2D)      res://scenes/world/world_prototype.tscn
│  ├─ Background (Sprite2D; centered=false, position=(0,0), region 1280×720)
│  ├─ Obstacles (StaticBody2D + CollisionShape2D)
│  ├─ NavigationRegion2D
│  ├─ YSort (Node2D; y_sort_enabled=true)
│  │  ├─ Player (PlayerController : CharacterBody2D)
│  │  └─ Portal (PortalController : Area2D)
│  └─ Boundary (StaticBody2D: стены по Rect2(0,0,1280,720))
├─ Camera (PrototypeCamera2D : Camera2D) res://scenes/camera/game_camera.tscn
├─ HUD (CanvasLayer, layer=10, follow_viewport_enabled=false)
│  └─ HudRoot (Control full-rect)        res://scenes/ui/hud.tscn
└─ Debug (Node)                          необязательный PrototypeDebug; без игровой правды
```

```text
Player (CharacterBody2D; origin = центр подошв на земле)
├─ FeetCollision (CollisionShape2D; компактный footprint у origin, не центр спрайта)
├─ NavigationAgent2D
├─ ClickMove (Node)
├─ Visual (Node2D)
│  ├─ GroundShadow (Sprite2D; не входит в метрику тела)
│  ├─ BodyPivot (Node2D; в (0,0))
│  └─ (опционально) слоты аксессуаров/эффектов
└─ Animator (Node)

Portal (Area2D) / Visual (Sprite2D, шейдер) / CollisionShape2D / PromptAnchor (Marker2D)
```

`Camera2D` и `HUD` не являются детьми `Player`: камера следует через корень координации, `CanvasLayer` не масштабируется zoom-ом. `YSort` содержит героя и портал; фон рисуется позади (`z_index=-1`), HUD — на отдельном слое.

## 3. Файлы и владельцы (будущие задачи)

| Зона | Файлы `res://…` | Единственный владелец |
|---|---|---|
| Интеграция | `project.godot`, `scenes/main.tscn`, `scripts/core/game_root.gd` | lead / integrator |
| Ввод и ядро | `scripts/core/{game_input,input_router,player_input_frame,prototype_config,prototype_debug}.gd` | core/input owner; `game_input.gd` уже создан lead |
| Игрок | `scripts/player/{player_state,player_controller,player_movement,click_move_controller,player_animator,player_visual}.gd`, `scenes/player/player.tscn` | player owner (`player_state.gd` уже создан) |
| Камера | `scripts/camera/{camera_controller,camera_math}.gd`, `scenes/camera/game_camera.tscn` | camera owner |
| Мир и портал | `scripts/world/{world_controller,world_layout}.gd`, `scripts/interactions/{portal_controller,interaction_controller,interaction_prompt}.gd`, `scenes/world/world_prototype.tscn`, `scenes/interactions/portal.tscn`, `shaders/portal_pulse.gdshader` | world/interactions owner |
| HUD | `scenes/ui/hud.tscn`, `scripts/ui/hud_view.gd`, только явно согласованные `prototype_assets/ui/*` | UI owner; существующие иконки/портрет — read-only |
| Тесты | `tests/test_runner.tscn`, `tests/screenshot_runner.tscn`, `tests/scripts/{test_runner,screenshot_runner,test_camera_math,test_player_movement,test_input_contract,test_world_and_portal,test_hud_and_flow}.gd` | test/QA owner |
| Ресурсы | `prototype_assets/environments/green_plaza_b3_world.png`, `prototype_assets/environments/green_plaza_b3_source_1280x704.png`, `prototype_assets/characters/luna_mage_cutout_draft.png`, `prototype_assets/ui/portrait_luna_round_draft.png`, `prototype_assets/icons/*.png`, `prototype_assets/PROVENANCE.json` | lead; для реализации read-only |

Перед параллельным запуском lead фиксирует непересекающиеся `OWNED FILES`; общий интерфейс меняется только владельцем. Субагент не коммитит, не ставит пакеты, не генерирует артефакты и не правит чужой файл — только предложение. Тесты и итоговый просмотр ведёт не автор проверяемого модуля. Словарь/шрифты без проверенной лицензии не добавлять.

## 4. Типизированные интерфейсы и поток данных

**Состояние.** Существующий `PlayerState` (`class_name PlayerState extends RefCounted`, `signal changed`) — это требуемый «PlainPlayerState»: обычные типизированные поля `display_name`, `title`, `level`, `max_hp`, `hp`, `max_mp`, `mp`, `body_screen_height: int`, `movement_speed: float`, `is_running`, `is_moving`, `facing_left`, без Node/ввода/физики. Владелец записи — контроллер/корень через методы состояния; `PlayerVisual` и `HudView` только читают `changed` и поля. `body_screen_height` — логическая высота видимого тела (не весь RGBA-bbox) при текущем zoom; не физические пиксели окна.

| Контракт | Тип/сигнатуры |
|---|---|
| `PlayerInputFrame : RefCounted` | `move_world: Vector2` (нормированный, диагональ ≤1), `run_held: bool`, `interact_pressed: bool`, `cancel_pressed: bool`, `reset_pressed: bool` |
| `InputRouter` | `sample_player_frame() -> PlayerInputFrame`; `consume_debug_actions() -> Array[StringName]`; `signal click_screen_requested(screen_position: Vector2)`; только левый клик, только `_unhandled_input` |
| `PlayerMovement` (pure) | `static func resolve_velocity(current_world: Vector2, direction_world: Vector2, run_held: bool, delta_seconds: float, config: PrototypeConfig) -> Vector2` — ускорение/торможение, sprint только при движении, независимость от FPS |
| `PlayerController` | `tick(frame: PlayerInputFrame, delta_seconds: float) -> void`; `set_move_target(world_target: Vector2) -> bool`; `cancel_click_move() -> void`; `teleport_to(anchor_world: Vector2) -> void`; `reset_to(anchor_world: Vector2) -> void`; `get_feet_anchor_world() -> Vector2`; сигналы `anchor_committed(anchor_world: Vector2, delta_seconds: float)`, `teleported(anchor_world: Vector2)`, `click_move_finished()` |
| `ClickMoveController` | `command_move_to(world_target: Vector2) -> bool`; `cancel() -> void`; `next_direction_world() -> Vector2`; `is_active() -> bool`; использует `NavigationAgent2D` только для направления, движение исполняет `PlayerController.move_and_slide()` |
| `PlayerAnimator` | `consume_state(state: PlayerState) -> void`; `signal clip_changed(clip: StringName)`; логические клипы `&"idle"`, `&"run"`; при отсутствии раскадровки допустима явно помеченная техническая анимация |
| `PlayerVisual` | `bind_state(state: PlayerState) -> void`; `set_body_screen_height(logical_px: int) -> void`; `get_feet_pivot_local() -> Vector2`; `get_body_height_world() -> float`; `signal presentation_changed()`; только визуальное представление |
| `PrototypeCamera2D` | `update_from_feet(anchor_world: Vector2, delta_seconds: float) -> void`; `snap_to_feet(anchor_world: Vector2) -> void`; `set_mode(mode: FollowMode) -> void`; `world_to_screen(world_position: Vector2) -> Vector2`; `screen_to_world(screen_position: Vector2) -> Vector2`; `get_actual_center_world() -> Vector2`; `signal view_changed(center_world: Vector2, logical_size: Vector2)` |
| `CameraMath` (pure) | типизированные статические функции `follow_center_from_feet`, `center_bounds`, `world_to_screen`, `screen_to_world`, `viewport_fits_world`; см. §6 |
| `PrototypeWorld` / `PrototypeWorldLayout` | `navigation_ready(signal)`; `get_spawn_anchor_world() -> Vector2`; `is_navigation_ready() -> bool`; layout — единственный источник `WORLD_RECT`, спавна, препятствий, навигеометрии и мировых точек портала; статические типизированные геттеры возвращают `Rect2`, `Vector2`, `Array[Rect2]`, `Array[PackedVector2Array]` |
| `PortalController` | поля `portal_id: StringName`, `prompt_text: String`, `interaction_radius_world: float`, `destination_anchor_world: Vector2`; `can_interact(anchor_world: Vector2) -> bool`; `request_activate(anchor_world: Vector2) -> bool`; сигнал `activated(portal_id: StringName, destination_anchor_world: Vector2)`; не двигает игрока сам |
| `InteractionController` | `bind_portals(portals: Array[PortalController]) -> void`; `update_nearby(anchor_world: Vector2) -> void`; `try_interact(anchor_world: Vector2) -> bool`; сигнал `prompt_changed(prompt: InteractionPrompt)`; `InteractionPrompt`: `portal_id: StringName`, `text: String`, `is_visible: bool` |
| `HudView` | `bind_state(state: PlayerState) -> void`; `set_interaction_prompt(prompt: InteractionPrompt) -> void`; `set_nameplate_anchor(screen_logical: Vector2, visible: bool) -> void`; `set_help_visible(shown: bool) -> void`; `set_hud_visible(shown: bool) -> void`; `show_toast(text: String) -> void`; сигнал `action_requested(action: StringName)` |
| `PrototypeDebug` | только диагностика/съёмка по командам корня; читает публичные методы, не меняет физику напрямую и не входит в игровые зависимости |

**Порядок тика.** `GameRoot._physics_process(dt)` вызывает `InputRouter.sample_player_frame()`, обрабатывает `reset/cancel/debug`, затем ровно один раз `PlayerController.tick(frame, dt)`. Контроллер после `move_and_slide()` испускает `anchor_committed`; корень синхронно вызывает `PrototypeCamera2D.update_from_feet(...)`, затем обновляет подсказку по `InteractionController.update_nearby(anchor)` и nameplate. `InputRouter` не двигает игрока; `PlayerController` не знает про HUD/камеру; камера не мутирует `PlayerState`.

**Поток клика/портала.** `InputRouter.click_screen_requested` → `GameRoot` преобразует через `camera.screen_to_world` → `player.set_move_target`. Клавиатурный `move_world != 0` отменяет click-маршрут. При `interact_pressed` корень вызывает `InteractionController.try_interact(anchor)`; портал проверяет дистанцию/состояние и испускает `activated`; корень вызывает `player.teleport_to(destination)`, `camera.snap_to_feet(destination)`, обновляет подсказку и HUD-toast. Активация только по E, не автоматически при входе в радиус; после телепорта — сброс velocity/click-маршрута и защита от повторного срабатывания в том же кадре.

## 5. `project.godot` и InputMap

| Ключ/группа | Канон 0.1 |
|---|---|
| `[application]` | `config/name="ProjectRPG - Playable Prototype 0.1"`, `config/version="0.1.0"`, `run/main_scene="res://main.tscn"`, `config/features=PackedStringArray("4.8", "GL Compatibility")` |
| Пользовательские данные | `config/use_custom_user_dir=true`, `config/custom_user_dir_name="ProjectRPG_PlayablePrototype_0_1"` — изолированный `user://` |
| Окно | `display/window/size/viewport_width=1280`, `…viewport_height=720`, `window_width_override=1280`, `window_height_override=720`, `resizable=true` |
| Stretch | **`display/window/stretch/mode="canvas_items"`, `display/window/stretch/aspect="expand"`** — как решено lead: без чёрных полей; логический viewport меняется на не-16:9. Не заменять на `keep` и не хардкодить 1280×720 в камере/HUD |
| Автозагрузка | только `GameInput="*res://scripts/core/game_input.gd"`; глобального event bus нет |
| Рендер | `rendering/renderer/rendering_method="gl_compatibility"`, `.mobile="gl_compatibility"` — рекомендация для Windows-прототипа, **требует фактической проверки** GL-драйвера, шейдеров и скриншотов; fallback только после отчёта и решения lead. Линейный фильтр текстур; `2d/snap/snap_2d_transforms_to_pixel=false` — кандидат, проверить на дрожание |

**Ввод.** `GameInput` (autoload) только регистрирует `InputMap` по `physical_keycode`; игровой код читает действия, не коды клавиш. Существующие имена сохранить: `move_left/right/up/down` = A/Left, D/Right, W/Up, S/Down; `run` = Shift; `interact` = E; `cancel` = Esc; `reset_position` = R. F1–F3 = `scale_90/105/120`; F4 = `toggle_hud`; F5 = `toggle_collision_debug`; F6 = `toggle_camera_info`; F7 = `cycle_camera_mode`; F8 = `screenshot` (ручной операторский хук, не автоматический тест); F9 = `toggle_technical_animation`; **F10 = `toggle_help` (принято, добавить в `game_input.gd` — на момент сверки отсутствовал)**; F11 = `toggle_fullscreen`.

Будущий touch: виртуальный стик формирует `PlayerInputFrame.move_world`, тап/UI-кнопка испускает те же `click_screen_requested`/флаги действий. `PlayerController`, камера и портал не меняются. Правая кнопка/орбита камеры отсутствуют. Неинтерактивные слои HUD имеют `mouse_filter=IGNORE`, иначе они перехватят клик до `_unhandled_input`.

## 6. Мир, камера и масштаб: проверка предложения

**Мир.** Исходный B3 — `1280×704` RGB; существующий `green_plaza_b3_world.png` получен reflect-pad по 8 px сверху/снизу без растяжения и равен `1280×720`. Это принято как техническая подложка `DRAFT_PROTOTYPE`: зеркальные полосы могут дать видимый шов на y≈8/712 — проверить на рендере; это не финальная бесшовная среда. Логический мир = `Rect2(0, 0, 1280, 720)` world-единиц; `Background` в (0,0), масштаб 1. Коллизии/навигация — приближения по рисунку, не извлечённая из картинки физическая карта.

**Обозначения и формулы.** `V = get_viewport_rect().size` — логический размер после `canvas_items + expand`; `Z = 1.25`; `Wv = V / Z` — видимый объём мира; `half = Wv / 2`; `a = Vector2(0.5, 0.575)` — целевая доля экрана для подошв; `P` — мировой якорь подошв.

```text
T(P)          = P - (a - 0.5) * Wv = P + Vector2(0, -0.075 * V.y / Z)  # желаемый центр
Cmin          = Vector2(0, 0) + half
Cmax          = Vector2(1280, 720) - half
C_actual      = clamp(T(P), Cmin, Cmax)   # при корректных bounds; см. ниже
screen_logical(p) = V / 2 + Z * (p - C_actual)
world_logical(s)  = C_actual + (s - V / 2) / Z
```

`Camera2D.zoom=(1.25,1.25)` в Godot 4 **увеличивает** объекты в 1.25 раза, поэтому видимая область равна `V/1.25`, а не `V*1.25`. `Camera2D` имеет `anchor_mode=ANCHOR_MODE_DRAG_CENTER`, `offset=(0,0)`, выключенные drag-поля, `ignore_rotation=true`, `rotation=0`, встроенные smoothing/limit-smoothing выключены; `limit_left/top/right/bottom = 0/0/1280/720` (это края мира, не диапазон центра). Центр задаёт контроллер через `global_position`; при сомнении авторитетен `get_screen_center_position()`, а не `global_position`. `Camera2D.offset` для кадрирования не использовать: он может вывести вид за limit. На 4.5 документация это подтверждает; поведение именно 4.8 проверить первым тестом.

| Логический viewport (пример окна) | `Wv` | Допустимый центр `C` | `T(640,414)` | Ноги на экране |
|---|---|---|---:|---|
| `1280×720` (1280×720, 1920×1080) | 1024×576 | x∈[512,768], y∈[288,432] | (640, 370.8) | **(640, 414)** = 50% × 57.5% |
| `1280×800` (1440×900) | 1024×640 | x∈[512,768], y∈[320,400] | (640, 366.0) | **(640, 460)** = 50% × 57.5% |
| `1600×720` (2400×1080) | 1280×576 | x=640, y∈[288,432] | (640, 370.8) | **(800, 414)** = 50% × 57.5% |

**Что принято, а что ограничение.** Подход жизнеспособен при динамическом `V`. Инвариант «ноги в (50%, 57.5%)» гарантируется только пока `T(P)` внутри `[Cmin,Cmax]`. При упоре в край камера фиксируется, и герой продолжает движение по экрану со скоростью `Z·|v_world|`. На 16:9 свободный ход камеры лишь 256×144 world-единиц (16:10 — 256×80; 20:9 — по X ноль). Это неизбежно для одного фона 1280×720 без выхода за мир; не писать «герой всегда в центре». Спавн-кандидат для тестов `P=(640,414)` world подходит всем строкам матрицы. Условие покрытия: `Wv.x≤1280` и `Wv.y≤720` (в матрице выполняется с равенством на 16:9 и 20:9). Вне этого диапазона `viewport_fits_world()` возвращает false, тест фиксирует нарушение, игра не заявляет инвариант покрытия.

**Масштаб и якорь.** `body_screen_height ∈ {90,105,120}` logical-px; это `H_screen = Z·H_world`, то есть `H_world=H_screen/Z ∈ {72,84,96}`. При 1280×720 доли тела = 12.5% / 14.58% / 16.67%; при 1280×800 базовое 105 даёт 13.125%, но пресет **90 даёт 11.25% — ниже ориентира 12.5–17.1%**, поэтому на 16:10 он только калибровочный, не «принятый масштаб». Если понадобится постоянная доля высоты на всех аспектах, это отдельное решение: например `H_screen = round(V.y·0.145833)` вместо фиксированных 105.

Декупаж `luna_mage_cutout_draft.png` — `768×768` RGBA; по `mockup_build_report.json` тело `H_src≈697 px` (волосы y≈47 до подошвы y≈744, без короны/крыльев/посоха/свечения), якорь подошв `a_src≈(447,744) px`. Для target logical `H_screen` масштаб спрайта в world: `s = H_screen / (Z·H_src)`; для 90/105/120 это ≈0.10330/0.12052/0.13773. Масштабировать только `BodyPivot`/спрайт относительно `a_src`; **не** `Player.scale`, не collision, не `NavigationAgent2D`, не камеру. Корень `Player` остаётся в точке подошв; коллизия смещена вверх и не зависит от F1–F3. Для отражения влево зеркалировать вокруг x-якоря подошвы (для исходной ширины 768: `x_src' = 768 - x_src`, якорь x→321), а не вокруг bbox/текстуры. После замены арта пересчитать метрики. Тень — отдельный дочерний слой; неймплейт — в HUD над короной по отдельной метрике, не по `body_screen_height`.

**Скорости и canvas.** Скорость задаётся в world px/s: экранная логическая `v_screen = Z·v_world`; физическая = `v_screen · коэффициенту растяжения окна`. При жёстком сопровождении в свободной зоне герой стоит на якоре, а мир прокручивается со скоростью `Z·v_world`; у края мира герой движется, фон стоит. Стартовые кандидаты (не утверждённые): walk 144 world/s → 180 logical px/s, run 216 world/s → 270 logical px/s (в диапазоне измеренной прокрутки референса 175–285 px/s). HUD в `CanvasLayer` не масштабируется `Camera2D.zoom`; его `Control` растягивается по `V`, а не по физическому размеру окна. Для клика использовать `event.position` в логическом viewport и `screen_to_world`; не применять zoom дважды. При resize `V` пересчитывается, `view_changed` обновляет HUD/nameplate; `Camera2D` при смене `V` делает snap.

**Режимы камеры.** `FollowMode.HARD` (по умолчанию, для приёмки): после `anchor_committed` `C = clamp(T(P), Cmin, Cmax)`, нулевой лаг. `FollowMode.SOFT` (только сравнение/диагностика): `C ← C + (T_clamped - C)·(1 - exp(-k·dt))`, затем clamp; стартовый кандидат `k≈12 s⁻¹`, без перескока; телепорт, reset и resize всегда делают snap к жёсткой цели, не меняя выбранный режим. F7 переключает режим для наблюдения; `SOFT` не считается принятым, пока лаг не измерен. В тестах проверять `get_screen_center_position()` и фактическую проекцию, а не только намерение.

## 7. Тестовые хуки, приёмка и ограничения доказательств

- **Обычная игра:** `main.tscn` не содержит автосценариев и не читает тестовые аргументы. `PrototypeDebug` обрабатывает только явные F5–F9/F11-действия; ручной F8-снимок и автоматический harness — разные точки входа. `tests/screenshot_runner.tscn` загружает основную сцену, задаёт состояние через публичные методы (без прямого доступа к приватным полям), ждёт отрисовку и сохраняет PNG/JSON в каталог, переданный оператором. В отчёт: размер окна, фактический `V`, zoom, режим, центр, мировой якорь, фактическая экранная позиция подошв, масштаб, видимость HUD, сценарий.
- **Плановые headless-команды** (выполняет lead/QA, не составитель документа): `Godot_v4.8-stable_win64_console.exe --headless --path C:\GameDev\ProjectRPG\client res://tests/test_runner.tscn`. Проверки: загрузка без ошибок; все действия InputMap включая F10; диагональ ≤1 и sprint только при движении; collision/bounds; путь по клику; camera math во всех трёх строках §6, round-trip `screen↔world`, clamp у краёв, HARD/ SOFT; соответствие world layout навигации; портал срабатывает только по E в радиусе и отменяет click-маршрут; HUD-binding не читает ввод. Headless проверяет логику, ввод, физику/навигацию, но **не** доказывает GL-рендер, шейдеры, шрифт/кириллицу, альфа-края, фактический масштаб или композицию.
- **Обязательный реальный рендер:** запуск с `--rendering-method gl_compatibility` и `--resolution 1280x720` (без `--headless`), затем снимки покоя, движения right/up, остановки, трёх масштабов 90/105/120, HUD вкл/выкл, подсказки и срабатывания портала, режима SOFT для сравнения; для адаптивности — фактические окна 1440×900, 1920×1080, 2400×1080, если они достигаются на рабочем столе. Снимать `get_viewport().get_texture().get_image()` после кадра отрисовки; отличать `PNG physical px` от логического `V` (например 1440×900 → 1280×800 logical). Каждый ключевой PNG фактически открывается независимым QA через `read_image`; без просмотра статус визуальной проверки — `UNVERIFIED`. Компиляция, Pillow-макет и headless-зелёный прогон не являются визуальной приёмкой.
- **Критерии готовности 0.1:** запускается и играется мышью/клавиатурой; 1280×720 HARD даёт ноги (640,414), тело 105 logical px, фон заполняет viewport без пустоты; 1440×900 сохраняет 57.5% и базовый масштаб в допустимой доле; портал и HUD работают; нет выхода за мир в матрице; DRAFT-статусы и ограничения видны в отчёте. Независимый визуальный статус — рекомендация; окончательное принятие/арт-утверждение — владелец.

**Сверка на момент составления:** в `client/project.godot` уже заданы имя, кастомный `user://`, 1280×720, `canvas_items`, `expand`, `gl_compatibility`; в `client/scripts/core/game_input.gd` нет F10 (`toggle_help` принят lead, добавить владельцу файла); `client/scripts/player/player_state.gd` уже содержит `PlayerState` и поля выше. Эти файлы не редактировались при подготовке контракта. Проверки, указанные здесь, — план приёмки, а не заявление об их выполнении.
