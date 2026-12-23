# Шаблон prompt для игровой иконки

**Назначение.** Черновая fantasy-anime иконка способности/предмета для проверки читаемости и стиля. Это `CONCEPT` в `generated/icons/`, не готовый UI-ассет. Для интерфейса в будущем понадобится отдельное утверждение и адаптация.

## 1. Признаки сильной иконки

- один центральный объект/символ, квадратная композиция;
- жирный читаемый силуэт, высокий контраст фокуса с фоном;
- ограниченная палитра с ясным главным акцентом (например, бирюзовый кристалл + золото на тёмном сине-фиолетовом фоне);
- контролируемая детализация: богатая в большом размере, но сохраняющая главную форму в 128/96/64 px;
- никаких букв, цифр, водяных знаков, сетки иконок, рамок интерфейса или персонажей, если это не задано отдельно;
- стиль hand-painted anime RPG, не flat vector/pixel/low poly/photo.

## 2. Каркас positive prompt

1. `A single polished fantasy anime MMORPG magic ability icon`.
2. Один центральный объект: например, luminous aquamarine magical crystal.
3. Окружающая энергия и детали: swirling blue arcane energy, elegant curved magical trails, small golden sparks, ornate but readable shape.
4. Фон/контраст: deep navy blue and violet background, controlled dramatic lighting, cyan highlights, rich gradients.
5. Композиция: centered, square, clean composition, one central object, bold readable silhouette, readable at small interface sizes.
6. Стиль/качество: professional hand-painted RPG skill icon artwork, highly polished, no text.

## 3. Negative prompt

`multiple icons, icon grid, letters, text, numbers, watermark, interface screenshot, character face, photorealistic objects, flat generic vector, pixel art, voxel, low poly, excessive detail, clutter, blur, noise, washed out, poor contrast`

## 4. Проверенный исходный пример TEST 03

**Параметры:** `1024×1024`, `seed=421003`, `steps=25`, `cfg=6.5`, `dpmpp_2m`, `karras`, `denoise=1.0`, `batch_size=1`.

**Positive:**

> A single polished fantasy anime MMORPG magic ability icon, centered luminous aquamarine magical crystal surrounded by swirling blue arcane energy, elegant curved magical trails, small golden sparks, deep navy blue and violet background, bold readable silhouette, professional hand-painted RPG skill icon artwork, dramatic but controlled lighting, beautiful cyan highlights, rich magical color gradients, high contrast focal point, square composition, clean composition, one central magical object, readable at small interface sizes, highly polished

**Negative:**

> multiple icons, icon grid, letters, text, numbers, watermark, interface screenshot, character face, photorealistic objects, flat generic vector, pixel art, voxel, low poly, excessive detail, clutter, blur, noise, washed out, poor contrast

**Что дал пример (фактический просмотр TEST 03):** яркий бирюзово-голубой кристаллический звездообразный центр в золотом филигранном кольце на тёмном сине-фиолетовом фоне с энергией/искрами. Иконка богатая, симметричная, высококонтрастная, без текста. Она выглядит скорее как декоративная эмблема/печать, чем простой предмет; золотая филигрань очень насыщенна. В уменьшенных копиях 128×128, 96×96, 64×64 бирюзовое ядро и золотой контур кольца сохраняют узнаваемость; на 64×64 тонкие детали и часть искр сливаются, но центральный объект читается. Это ограничение детализации, не разрешение менять пропорции при уменьшении.

## 5. Уменьшенные копии

После успешной генерации оригинала создай PNG `128×128`, `96×96`, `64×64` только равномерным уменьшением исходника (например Pillow LANCZOS), без кадрирования и растяжения. Сохрани рядом JSON-метаданные производной: исходный файл/хеш, размер варианта, новый output_sha256, операцию. Открой оригинал и каждую копию через `read_image`. Для TEST 03 при OOM разрешено повторить с `768×768`; максимум два дополнительных повтора на тест.
