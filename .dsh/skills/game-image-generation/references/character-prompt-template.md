# Шаблон prompt для концепта персонажа

**Назначение.** Черновик оригинального персонажа ProjectRPG для визуального исследования. Результат — `CONCEPT` в `generated/characters/`, не финальный игровой арт. Перед использованием сверься с утверждённым арт-направлением (Anime Chibi, главный герой ≈2,3–2,8 головы, выразительное лицо, многослойный костюм, читаемый силуэт).

## 1. Что определить до prompt

- `asset_id` (например `mage_concept_001`), роль/класс, назначение концепта.
- Утверждённые признаки внешности/пропорций и что остаётся на согласование владельца. Не фиксируй случайный результат как канонический герой.
- Нужны ли крылья/оружие/корона как отдельные слои; помни, что они меняют силуэт и не должны скрывать проблемы тела.
- Безопасные визуальные ограничения: оригинальный персонаж, без копирования конкретного героя/логотипа/композиции ToW, без текста/водяных знаков, без лишних фигур.

## 2. Каркас positive prompt

1. **Тип и оригинальность:** `a single original ... fantasy MMORPG character concept art`.
2. **Роль и полный кадр:** класс/роль, `full body character design`, `complete character visible from head to feet`.
3. **Пропорции:** `chibi`, `approximately two and a half heads tall` (для главного героя ProjectRPG ориентир 2,3–2,8 головы; не формулируй как измерение результата).
4. **Лицо/глаза/волосы:** выразительные глаза, форма лица, цвет и слоистая причёска; детали, читаемые в игровом масштабе.
5. **Костюм/материалы:** цветовая схема, многослойность, ткани/кожа/металл, орнамент, обувь; избегай смешения несовместимых эпох без причины.
6. **Аксессуары/магия:** корона, посох/оружие, кристалл, крылья/аура — явно опиши форму, цвет и роль; не позволяй им перекрыть голову/тело.
7. **Свет/цвет/фон:** мягкий живописный свет, гармоничные пастельные акценты, нейтральный светлый фон, мягкая контактная тень, centred composition, front three-quarter view.
8. **Стиль/качество:** polished stylized fantasy game character illustration, readable silhouette, professional concept art.

## 3. Negative prompt — обязательные группы

- **Неверный стиль:** photorealistic, realistic human, low poly, voxel, pixel art, geometric primitive, rough sketch, unfinished drawing.
- **Пропорции/анатомия:** adult body proportions, tall elongated body, deformed hands, malformed limbs, extra arms/legs, missing limbs.
- **Композиция:** multiple characters, duplicate character, cropped head/feet, ugly, blurry, low quality, noisy background.
- **Артефакты:** text, signature, watermark, logo, excessive bloom, harsh shadows.

## 4. Проверенный исходный пример TEST 01

**Параметры:** `768×768`, `seed=421001`, `steps=25`, `cfg=6.5`, `dpmpp_2m`, `karras`, `denoise=1.0`, `batch_size=1`.

**Positive:**

> A single original adorable anime fantasy MMORPG chibi mage character, full body character design, approximately two and a half heads tall, large expressive turquoise anime eyes, soft silver white layered hair, small elegant fantasy crown, dark teal and ivory layered wizard costume, delicate gold embroidery, miniature leather boots, small ornate magical staff with a glowing aquamarine crystal, translucent magical wings, beautiful carefully drawn clothing details, cute and expressive face, polished stylized fantasy game character illustration, soft painterly shading, harmonious pastel colors, clear readable silhouette, centered composition, front three-quarter view, neutral light background, soft contact shadow, complete character visible from head to feet, professional game concept art

**Negative:**

> photorealistic, realistic human, adult body proportions, tall elongated body, low poly, voxel, pixel art, geometric primitive, rough sketch, unfinished drawing, ugly, deformed hands, malformed limbs, extra arms, extra legs, missing limbs, duplicate character, multiple characters, cropped feet, cropped head, text, signature, watermark, logo, blurry, low quality, noisy background, excessive bloom, harsh shadows

**Что дал пример (фактический просмотр TEST 01):** аккуратный полнофигурный чиби-маг с белыми слоистыми волосами, короной, крупными голубовато-бирюзовыми глазами, богатым бело-золотым костюмом с тёмно-бирюзовым плащом и большим светящимся посохом; силуэт читаемый. Отклонения от prompt: крылья получились белыми перьевыми, а не полупрозрачными магическими; корона/посох крупнее описанного; «dark teal costume» проявился скорее в плаще/подкладке; тень под ногами неочевидна. Это концепт, не утверждённый герой.

## 5. Правила итерации

Повторяй только по конкретной причине (обрезка, неверные пропорции, нечитаемое лицо/руки, не тот стиль). Меняй один–два связанных параметра/фразы, сохраняй seed как контроль или явно фиксируй его изменение. Всего не более двух дополнительных повторов без нового решения владельца. Не пытайся «докрутить» до финального производственного ассета на этом этапе.
