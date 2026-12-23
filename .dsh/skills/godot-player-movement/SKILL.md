---
name: godot-player-movement
description: Implement and verify foot-anchored CharacterBody2D movement, normalized input, click-to-move near collision walls and scale-independent player visuals for the ProjectRPG prototype.
---

# Godot Player Movement — проверенный подход Playable Prototype 0.1

## Когда использовать

При изменении движения Луны, масштаба/визуального представления, ввода или маршрутов A* в ProjectRPG. Ниже — фактически работающая архитектура и пойманные граничные случаи; это не окончательная боевая/сетевая модель.

## Файлы и ответственность

- `client/scripts/player/player_state.gd` — данные (`display_name`, level, HP/MP, body height, speed/running/moving/facing), без физики.
- `player_body.gd` (`LunaPlayer extends CharacterBody2D`) — ввод, скорость, `move_and_slide`, auto-маршрут, сброс. Origin = точка подошв.
- `player_visual.gd` — только cutout/масштаб/техническая анимация; `player_shadow.gd` — мягкая процедурная тень; `scenes/player/luna.tscn` собирает.
- Камера/HUD/коллизии мира не должны менять state игрока напрямую. UI-модалка блокирует ввод через `set_movement_enabled(false)`.

## Движение: обязательные инварианты

1. `motion_mode = MOTION_MODE_FLOATING`, `move_and_slide()` в `_physics_process`. Скорость в world px/s; **не умножать velocity на delta** перед `move_and_slide` — Godot сам использует delta.
2. `Input.get_vector("move_left","move_right","move_up","move_down")` возвращает нормализованное направление; сумма с joystick вектором ограничивается длиной≤1. Скорость `walk_speed=180`, `run_speed=260` (Shift action `run`). Угловая скорость диагонали не выше прямой.
3. Нет ввода/маршрута → `velocity=ZERO`, state speed0 немедленно; никакого скольжения/остаточной скорости. При отпускании Run скорость возвращается к Walk без отдыха.
4. Ручной keyboard/arrow/joystick ввод с ненулевой длиной немедленно отменяет auto-маршрут. Joystick-вектор нормируется; UI-модалка/скрытый HUD не должны оставлять его активным.
5. Коллайдер — только нижняя часть тела: `CapsuleShape2D radius6.5 height20` центр `(0,-7)` world px. Крылья/посох/корона/свечение не входят в физический shape. Не заменять это большим bbox.

## Клик по земле и A* на сетке

- `PlazaNavigation` строит эродированную маску ячеек8×8 world px из `client/data/green_plaza_layout.json`; одна и та же маска создаёт `StaticBody2D`-стенки, `AStarGrid2D` и цвет F5. Маршрут возвращает центры ячеек; диагональ `DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES`, чтобы не срезать углы.
- `GameRoot._unhandled_input` принимает только необработанный UI левый клик, переводит `camera.screen_to_world(event.position)`. `Navigation.find_path` возвращает пустой массив для заблокированной/внешней точки → движения нет, показывается подсказка. UI Controls с STOP забирают клик раньше; full-screen HUD root имеет IGNORE.
- Auto идёт шагом180; Shift его не ускоряет. Waypoints — центры клеток. Промежуточный tolerance3px мал, чтобы не срезать углы; **финальный7px** нужен, потому что капсула у стены останавливается на5–8px раньше центра клетки. Без этого был реальный вечный stall у портала.
- Stall detection: если остаток до waypoint не уменьшился на0.25px за0.35с, при remaining≤7px продвинуться/завершить, иначе отменить auto и остановиться. Сбрасывать счётчики при новом пути/смене waypoint/остановке. Не оставлять `is_auto_moving()==true` при нулевом фактическом продвижении.
- После завершения `set_auto_path` у цели velocity0, in range портала определяется реальной дистанцией. R-сброс: `reset_to_position(start)`, затем `camera.snap_to_target()`, очистить debug route.

## Масштаб и визуал без переписывания логики

- Исходный RGBA cutout768², `DRAFT`, не менять. Тело/якорь: высота `697 px`, подошвы `(447,744)` в текстуре. Camera zoom `1.25`.
- Для target screen height `90/105/120` logical px: `world_body=target/1.25 =72/84/96`; `scale=(target/1.25)/697`. Sprite centered=false, позиция `(-447,-744)*scale`, чтобы подошвы точно совпали с origin тела. Масштабировать только визуальный дочерний узел, не `CharacterBody2D.scale`.
- HUD/индикаторы не должны менять логическую скорость при смене визуального размера. `PlayerState.body_screen_height` синхронизируется с visual/shadow. Тень — мягкие прозрачные эллипсы радиусом≈29 world px при105, без коллайдера; подъём/наклон анимации не должен заметно отрывать подошвы.
- Техническая анимация (F9) — только малые breathing/sway/bob; toggle off возвращает точную rest-позу. Отражение всего cutout **отключено** (`flip_h` всегда false): у исходника асимметричные посох и крылья, и мгновенное зеркало при развороте выглядело как скачок позы (независимый QA 0.1, кадры020→021). `state.facing_left` остаётся логическим состоянием для будущих направленных анимаций, но не меняет сторону статичной иллюстрации. Это **не** ходьба и не rig; не продавать как готовую анимацию.
- Тёплая коррекция `modulate≈(1.03,1.01,0.97)` осторожна; исходный файл не перезаписывается. Плотный ореол посоха остаётся ограничением исходного cutout.

## Как проверить изменение

```powershell
$g = 'C:\GameDev\Tools\Godot\Godot_v4.8-stable_win64_console.exe'
& $g --headless --path client --check-only --script res://scripts/player/player_body.gd
& 'C:\Users\nikitos\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe' -B tests\run_tests.py
```

Реальные ориентиры 0.1: за0.35с walk даёт63px, run91px; диагональ walk44.55px на ось, run64.35px; скорость остаётся180/260. Из открытой центральной площадки A* до портала идёт≈2.5с и останавливается≈7.5px от триггера, `in_portal_range=true`, `is_auto_moving=false`. Проверять state **во время** удержания клавиши и скорость/дрейф после отпускания. Реальные PNG-изменения 90/105/120 смотреть через `read_image`; headless math недостаточен для арт-приёмки.

## Границы

Не добавлять произвольные конечности, не считать зеркалирование/дыхание полноценными направленными анимациями, не менять скорость из-за Shift для auto-маршрута, не обходить коллизии ручным телепортом в обычной игре. Будущие риги/экипировка/слои заменяют `PlayerVisual`, сохраняя state/controller API.
