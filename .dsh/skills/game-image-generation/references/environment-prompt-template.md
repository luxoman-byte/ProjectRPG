# Шаблон prompt для концепта окружения

**Назначение.** Локальный черновой концепт среды ProjectRPG для проверки модели/стиля; не игровой скриншот, не готовая локация. Результат — `CONCEPT` в `generated/environments/`.

## 1. Обязательные пространственные ориентиры

В prompt явно описывай:

- оригинальный сказочный anime-fantasy MMORPG town/landscape;
- **высокий диагональный обзор сверху** / elevated diagonal top-down three-quarter gameplay camera, approximately 45 degree downward viewing angle — как стартовый ориентир, не выдавай сгенерированный ракурс за измеренный;
- **no sky, no visible horizon, ground fills entire image**;
- играбельную центральную область / readable walkable central area и понятные пути;
- передний план (обрамление/детали), средний план (герой может там двигаться), задний план/визуальное замыкание, фокусную точку;
- контролируемую плотность декора и читаемые интерактивные объекты;
- художественные текстуры, мягкий рассеянный свет, контактные тени, живописный сказочный характер;
- палитру: спокойная база + локальные насыщенные/тёплые акценты.

## 2. Каркас positive prompt

1. **Жанр/объект:** original anime fantasy MMORPG town environment concept art.
2. **Камера/рамка:** elevated diagonal top-down three-quarter gameplay camera, ~45° downward, no sky, no horizon, ground fills image.
3. **Биом и покрытия:** сезон/материалы (например зимний город: stone pathways with soft snow, snow-covered roofs), характер поверхностей.
4. **Архитектура/природа:** сказочные здания, деревья, лестницы; признаки масштаба и глубины.
5. **Свет/атмосфера:** soft ambient lighting, subtle contact shadows, warm golden lantern light vs cool blue palette.
6. **Композиция:** balanced layout, clear focal area, readable central routes, controlled detail density, charming toy-like painterly world.
7. **Стиль:** polished anime role-playing game environment concept art, handcrafted painterly textures, environment only.

## 3. Negative prompt

`first person view, over the shoulder camera, low camera angle, visible horizon, visible sky, sunset sky, photorealistic, realistic city, modern roads, cars, skyscrapers, pixel art, voxel, generic low poly, geometric primitives, flat vector art, empty terrain, barren landscape, harsh shadows, excessive contrast, extreme saturation, text, logo, watermark, interface, HUD, characters, people, blurry, unfinished artwork`

## 4. Проверенный исходный пример TEST 02

**Параметры:** `1152×768`, `seed=421002`, `steps=25`, `cfg=6.5`, `dpmpp_2m`, `karras`, `denoise=1.0`, `batch_size=1`.

**Positive:**

> Beautiful original anime fantasy MMORPG town environment, elevated diagonal top-down three-quarter gameplay camera, approximately 45 degree downward viewing angle, no sky, no visible horizon, ground fills entire image, playable winter town square, intricately painted stone pathways with soft snow, small decorative blue and white street lamps, warm golden lantern light, elegant pastel fantasy architecture, snow-covered roofs, delicate winter trees, flower-shaped ice decorations, magical glowing crystals, decorative stone staircases, handcrafted painterly game textures, soft ambient lighting, subtle contact shadows, charming toy-like fantasy world, detailed environment design, readable walkable central area, balanced composition, cool blue pastel palette with small warm gold accents, polished anime role playing game environment concept art, landscape composition, environment only

**Negative:**

> first person view, over the shoulder camera, low camera angle, visible horizon, visible sky, sunset sky, photorealistic, realistic city, modern roads, cars, skyscrapers, pixel art, voxel, generic low poly, geometric primitives, flat vector art, empty terrain, barren landscape, harsh shadows, excessive contrast, extreme saturation, text, logo, watermark, interface, HUD, characters, people, blurry, unfinished artwork

**Что дал пример (фактический просмотр TEST 02):** зимняя сказочная деревня/площадь с заснеженными крышами, тёплыми окнами и фонарями, розоватыми деревьями, каменными дорожками и лестницами; горизонт и небо отсутствуют, кадр заполнен средой; палитра голубовато-сиреневая с тёплым золотом. Недостатки концепта: обзор скорее умеренно-высокий 3/4, а не строго top-down; центральная игровая площадь читается не идеально, композиция плотная и здания обрезаны по краям; лестницы/дорожки местами хаотично соединяются, мелкие фонари деформированы, сине-белые фонари выражены слабо. Это ограничения концепта, не доказательство готовности игровой камеры.

## 5. Если не хватает VRAM

Для TEST 02 при CUDA OOM разрешён один разрешённый шаг уменьшения: `1152×768 → 896×640` (оба размера в пределах лимитов). Максимум два дополнительных повтора на тест, каждый — только после фиксации реальной ошибки и проверки свободной VRAM. Не меняй модель/VAE, не закрывай чужие программы и не отключай защиту. Сохрани прежнюю попытку и причину.
