#!/usr/bin/env python3
"""Утверждённая локальная генерация концепта SDXL Base 1.0 через ComfyUI.

Только stdlib. Шаблон workflow фиксирован в tools/art/workflows и не принимается
из аргументов командной строки. Адаптер не скачивает модели/пакеты, не меняет
настройки, не удаляет и не прерывает чужие задания.
"""

from __future__ import annotations

import argparse
import copy
import hashlib
import json
import math
import os
import re
import sys
import time
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

# Импорт по явным именам (модуль находится рядом с этим файлом при запуске скрипта).
from comfy_client import (  # noqa: E402
    ComfyAPIError,
    ComfyClient,
    ComfyConnectionError,
    ComfyError,
    ComfyJobError,
    ComfyTimeoutError,
    parse_png_dimensions,
    sha256_bytes,
)

ART_ROOT = Path(__file__).resolve().parent
PROJECT_ROOT = ART_ROOT.parents[1]
CONFIG_DIR = ART_ROOT / "config"
MODELS_CONFIG = CONFIG_DIR / "models.json"
PRESETS_CONFIG = CONFIG_DIR / "presets.json"
GENERATED_ROOT = PROJECT_ROOT / "generated"

ALLOWED_NODE_CLASSES = {
    "CheckpointLoaderSimple",
    "CLIPTextEncode",
    "EmptyLatentImage",
    "KSampler",
    "VAEDecode",
    "SaveImage",
}


class ValidationError(ValueError):
    """Локальные параметры/конфиг не прошли проверку до API-вызова."""


def _read_json(path: Path) -> dict[str, Any]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise ValidationError(f"Не удалось прочитать JSON {path}: {exc}") from exc
    if not isinstance(value, dict):
        raise ValidationError(f"Ожидался JSON-объект в {path}.")
    return value


def load_models_config() -> dict[str, Any]:
    cfg = _read_json(MODELS_CONFIG)
    if cfg.get("schema_version") != 1 or not isinstance(cfg.get("models"), list):
        raise ValidationError("models.json имеет неожидаемую структуру.")
    for item in cfg["models"]:
        if not isinstance(item, dict):
            raise ValidationError("Запись модели в models.json должна быть объектом.")
        for key in ("id", "checkpoint_filename", "sha256", "license_reference", "approved"):
            if key not in item:
                raise ValidationError(f"В models.json у модели нет поля {key}.")
        if not isinstance(item.get("approved"), bool):
            raise ValidationError(f"Поле approved у модели {item.get('id')} должно быть true/false.")
        if not re.fullmatch(r"[0-9a-f]{64}", str(item.get("sha256", ""))):
            raise ValidationError("Некорректный SHA-256 в models.json.")
    return cfg


def load_presets_config() -> dict[str, Any]:
    cfg = _read_json(PRESETS_CONFIG)
    if cfg.get("schema_version") != 1 or not isinstance(cfg.get("presets"), dict):
        raise ValidationError("presets.json имеет неожидаемую структуру.")
    return cfg


def select_preset(model_id: str | None, preset_name: str | None) -> tuple[dict[str, Any], dict[str, Any], dict[str, Any], dict[str, Any]]:
    models_cfg = load_models_config()
    presets_cfg = load_presets_config()
    name = preset_name or presets_cfg.get("default_preset")
    presets = presets_cfg["presets"]
    if not isinstance(name, str) or name not in presets:
        raise ValidationError(f"Неизвестный утверждённый preset: {name!r}.")
    preset = presets[name]
    if not isinstance(preset, dict):
        raise ValidationError(f"Preset {name} должен быть объектом.")
    chosen_model_id = model_id or preset.get("model_id")
    if chosen_model_id != preset.get("model_id"):
        raise ValidationError(
            f"Модель {model_id!r} не соответствует утверждённому preset {name!r} "
            f"(ожидается {preset.get('model_id')!r})."
        )
    by_id = {item["id"]: item for item in models_cfg["models"] if isinstance(item, dict)}
    if chosen_model_id not in by_id:
        raise ValidationError(f"Модель {chosen_model_id!r} отсутствует в утверждённом реестре models.json.")
    model = by_id[chosen_model_id]
    if model.get("approved") is not True:
        raise ValidationError(
            f"Модель {chosen_model_id!r} отключена в models.json (approved=false). Генерация остановлена."
        )
    return preset, model, models_cfg, presets_cfg


def resolve_workflow_path(preset: dict[str, Any]) -> Path:
    rel = preset.get("workflow")
    if not isinstance(rel, str) or not rel:
        raise ValidationError("В preset не указан workflow.")
    path = (ART_ROOT / rel).resolve()
    if not path.is_relative_to((ART_ROOT / "workflows").resolve()):
        raise ValidationError("Шаблон workflow должен находиться только в tools/art/workflows/.")
    if not path.is_file():
        raise ValidationError(f"Утверждённый шаблон workflow не найден: {path}")
    return path


def load_template(path: Path) -> dict[str, Any]:
    template = _read_json(path)
    if not isinstance(template, dict) or not template:
        raise ValidationError("Шаблон workflow пуст или имеет неверный формат.")
    classes: list[str] = []
    for node_id, node in template.items():
        if not isinstance(node_id, str) or not isinstance(node, dict):
            raise ValidationError("Узлы workflow должны быть объектами с строковыми ID.")
        class_type = node.get("class_type")
        if not isinstance(class_type, str) or not isinstance(node.get("inputs"), dict):
            raise ValidationError(f"Узел {node_id} не содержит class_type/inputs.")
        if class_type not in ALLOWED_NODE_CLASSES:
            raise ValidationError(
                f"Узел {node_id} класса {class_type!r} не разрешён. Разрешены только: {sorted(ALLOWED_NODE_CLASSES)}."
            )
        classes.append(class_type)
    counts = {name: classes.count(name) for name in ALLOWED_NODE_CLASSES}
    expected_counts = {name: (2 if name == "CLIPTextEncode" else 1) for name in ALLOWED_NODE_CLASSES}
    if set(classes) != ALLOWED_NODE_CLASSES or counts != expected_counts:
        raise ValidationError(
            "Утверждённый минимальный workflow должен содержать один узел каждого разрешённого класса "
            "и два CLIPTextEncode (positive и negative)."
        )
    return template


def normalize_prompt(value: str, *, name: str, max_chars: int) -> str:
    if not isinstance(value, str):
        raise ValidationError(f"{name} должен быть строкой.")
    normalized = re.sub(r"\s+", " ", value).strip()
    if not normalized and name == "positive prompt":
        raise ValidationError("Positive prompt не может быть пустым.")
    if len(normalized) > max_chars:
        raise ValidationError(f"{name} длиннее допустимых {max_chars} символов.")
    if any(ord(ch) < 32 for ch in normalized):
        raise ValidationError(f"{name} содержит управляющие символы.")
    return normalized


def validate_parameters(
    *,
    preset: dict[str, Any],
    models_cfg: dict[str, Any],
    presets_cfg: dict[str, Any],
    asset_id: str,
    category: str,
    positive_prompt: str,
    negative_prompt: str,
    width: int,
    height: int,
    seed: int,
    steps: int,
    cfg: float,
) -> dict[str, Any]:
    limits = presets_cfg.get("limits")
    if not isinstance(limits, dict):
        raise ValidationError("В presets.json отсутствует limits.")
    if not isinstance(asset_id, str) or not re.fullmatch(r"[a-z][a-z0-9_]{2,63}", asset_id):
        raise ValidationError("asset_id: используйте 3–64 символа [a-z0-9_], начиная с маленькой латинской буквы.")
    allowed_categories = presets_cfg.get("allowed_categories")
    if not isinstance(allowed_categories, list) or category not in allowed_categories:
        raise ValidationError(f"Категория {category!r} не разрешена: {allowed_categories}.")
    for field_name, value in (("width", width), ("height", height), ("seed", seed), ("steps", steps)):
        if type(value) is not int:
            raise ValidationError(f"{field_name} должен быть целым числом.")
    if not math.isfinite(float(cfg)):
        raise ValidationError("cfg должен быть конечным числом.")
    min_side = int(limits["min_side"])
    max_side = int(limits["max_side"])
    multiple = int(limits["multiple_of"])
    if not (min_side <= width <= max_side and min_side <= height <= max_side):
        raise ValidationError(f"Ширина и высота должны быть в диапазоне {min_side}..{max_side} px.")
    if width % multiple != 0 or height % multiple != 0:
        raise ValidationError(f"Ширина и высота должны быть кратны {multiple} px.")
    max_pixels = int(limits["max_pixels"])
    if width * height > max_pixels:
        raise ValidationError(
            f"Площадь {width}x{height}={width * height} px превышает лимит {max_pixels} px² (≈1,05 мегапикселя)."
        )
    if int(limits.get("batch_size", 1)) != 1 or preset.get("batch_size") != 1:
        raise ValidationError("Разрешён только batch_size=1 (одно изображение за запуск).")
    if not (int(limits["min_steps"]) <= steps <= int(limits["max_steps"])):
        raise ValidationError(f"steps должен быть в диапазоне {limits['min_steps']}..{limits['max_steps']}.")
    if not (float(limits["min_cfg"]) <= float(cfg) <= float(limits["max_cfg"])):
        raise ValidationError(f"cfg должен быть в диапазоне {limits['min_cfg']}..{limits['max_cfg']}.")
    if not (0 <= seed <= 2**64 - 1):
        raise ValidationError("seed должен быть в диапазоне 0..2^64-1 (unsigned 64-bit).")
    if preset.get("denoise") != 1.0:
        raise ValidationError("Для text-to-image утверждён denoise=1.0.")
    for field_name in ("sampler_name", "scheduler"):
        if not isinstance(preset.get(field_name), str) or not preset[field_name]:
            raise ValidationError(f"В preset отсутствует {field_name}.")
    positive = normalize_prompt(positive_prompt, name="positive prompt", max_chars=int(limits["max_prompt_chars"]))
    negative = normalize_prompt(negative_prompt, name="negative prompt", max_chars=int(limits["max_prompt_chars"]))
    return {
        "asset_id": asset_id,
        "category": category,
        "positive_prompt": positive,
        "negative_prompt": negative,
        "width": width,
        "height": height,
        "seed": seed,
        "steps": steps,
        "cfg": float(cfg),
        "sampler_name": preset["sampler_name"],
        "scheduler": preset["scheduler"],
        "denoise": 1.0,
        "batch_size": 1,
    }


def _substitute(value: Any, substitutions: dict[str, Any]) -> Any:
    if isinstance(value, dict):
        return {key: _substitute(item, substitutions) for key, item in value.items()}
    if isinstance(value, list):
        return [_substitute(item, substitutions) for item in value]
    if isinstance(value, str) and value in substitutions:
        return copy.deepcopy(substitutions[value])
    return value


def render_workflow(
    template: dict[str, Any],
    *,
    model: dict[str, Any],
    params: dict[str, Any],
    filename_prefix: str,
) -> dict[str, Any]:
    substitutions: dict[str, Any] = {
        "__POSITIVE_PROMPT__": params["positive_prompt"],
        "__NEGATIVE_PROMPT__": params["negative_prompt"],
        "__WIDTH__": params["width"],
        "__HEIGHT__": params["height"],
        "__SEED__": params["seed"],
        "__STEPS__": params["steps"],
        "__CFG__": params["cfg"],
        "__SAMPLER_NAME__": params["sampler_name"],
        "__SCHEDULER__": params["scheduler"],
        "__FILENAME_PREFIX__": filename_prefix,
    }
    workflow = _substitute(copy.deepcopy(template), substitutions)
    validate_rendered_workflow(workflow, model=model, params=params, filename_prefix=filename_prefix)
    return workflow


def validate_rendered_workflow(
    workflow: dict[str, Any],
    *,
    model: dict[str, Any],
    params: dict[str, Any],
    filename_prefix: str,
) -> None:
    by_class: dict[str, dict[str, Any]] = {}
    for node in workflow.values():
        if isinstance(node, dict) and isinstance(node.get("class_type"), str):
            by_class[node["class_type"]] = node
    if set(by_class) != ALLOWED_NODE_CLASSES:
        raise ValidationError("Итоговый workflow содержит неверный набор узлов.")
    ckpt = by_class["CheckpointLoaderSimple"]["inputs"]
    if ckpt.get("ckpt_name") != model["checkpoint_filename"]:
        raise ValidationError("Workflow ссылается не на утверждённый checkpoint.")
    sampler = by_class["KSampler"]["inputs"]
    expected = {
        "seed": params["seed"],
        "steps": params["steps"],
        "cfg": params["cfg"],
        "sampler_name": params["sampler_name"],
        "scheduler": params["scheduler"],
        "denoise": 1.0,
    }
    for key, value in expected.items():
        if type(sampler.get(key)) is not type(value) or sampler.get(key) != value:
            raise ValidationError(f"KSampler.{key} после подстановки имеет неожиданное значение {sampler.get(key)!r}.")
    latent = by_class["EmptyLatentImage"]["inputs"]
    if latent.get("width") != params["width"] or latent.get("height") != params["height"] or latent.get("batch_size") != 1:
        raise ValidationError("EmptyLatentImage получил неверные размеры/batch_size.")
    positive = by_class["CLIPTextEncode"]["inputs"]
    # Два CLIPTextEncode различаем по ID в конкретном утверждённом шаблоне: 5 — positive, 6 — negative.
    if workflow.get("5", {}).get("inputs", {}).get("text") != params["positive_prompt"]:
        raise ValidationError("Positive prompt не подставился в узел 5.")
    if workflow.get("6", {}).get("inputs", {}).get("text") != params["negative_prompt"]:
        raise ValidationError("Negative prompt не подставился в узел 6.")
    if by_class["SaveImage"]["inputs"].get("filename_prefix") != filename_prefix:
        raise ValidationError("filename_prefix не подставился в SaveImage.")
    # Убедиться, что не осталось неразрешённых маркеров шаблона.
    text = json.dumps(workflow, ensure_ascii=False)
    for marker in ("__POSITIVE_PROMPT__", "__NEGATIVE_PROMPT__", "__WIDTH__", "__HEIGHT__", "__SEED__", "__STEPS__", "__CFG__", "__SAMPLER_NAME__", "__SCHEDULER__", "__FILENAME_PREFIX__"):
        if marker in text:
            raise ValidationError(f"В workflow остался неразрешённый маркер {marker}.")


def validate_against_object_info(
    *,
    client: ComfyClient,
    object_info: dict[str, Any],
    model: dict[str, Any],
    params: dict[str, Any],
) -> list[str]:
    for class_type in sorted(ALLOWED_NODE_CLASSES):
        if class_type not in object_info:
            raise ValidationError(f"Установленный ComfyUI не содержит обязательный стандартный узел {class_type}.")
    try:
        checkpoint_choices = object_info["CheckpointLoaderSimple"]["input"]["required"]["ckpt_name"][0]
        sampler_options = object_info["KSampler"]["input"]["required"]["sampler_name"][0]
        scheduler_options = object_info["KSampler"]["input"]["required"]["scheduler"][0]
    except (KeyError, IndexError, TypeError) as exc:
        raise ValidationError("Не удалось прочитать схемы разрешённых узлов из /object_info.") from exc
    checkpoints = [str(x) for x in checkpoint_choices] if isinstance(checkpoint_choices, list) else []
    if model["checkpoint_filename"] not in checkpoints:
        raise ValidationError(
            f"Утверждённая модель {model['checkpoint_filename']} не обнаружена CheckpointLoaderSimple. "
            f"Доступно: {checkpoints}. Убедитесь, что файл полностью проверен и имеет конечное имя .safetensors."
        )
    if params["sampler_name"] not in sampler_options:
        raise ValidationError(f"Sampler {params['sampler_name']!r} отсутствует в установленном ComfyUI.")
    if params["scheduler"] not in scheduler_options:
        raise ValidationError(f"Scheduler {params['scheduler']!r} отсутствует в установленном ComfyUI.")
    # Клиентский метод ещё раз проверяет именно обнаружение модели через реальный API.
    detected = client.list_checkpoints(object_info)
    if model["checkpoint_filename"] not in detected:
        raise ValidationError("Повторная проверка /object_info не нашла утверждённый checkpoint.")
    return checkpoints


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


def iso_utc(dt: datetime) -> str:
    return dt.astimezone(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")


def ms_to_iso_utc(value: int | None) -> str | None:
    if value is None:
        return None
    return datetime.fromtimestamp(value / 1000.0, tz=timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")


def _unique_base(destination: Path, asset_id: str, timestamp: str) -> tuple[Path, Path, str]:
    for _ in range(20):
        suffix = uuid.uuid4().hex[:8]
        png = destination / f"{asset_id}_{timestamp}_{suffix}.png"
        metadata = destination / f"{asset_id}_{timestamp}_{suffix}.json"
        if not png.exists() and not metadata.exists():
            return png, metadata, suffix
    raise ValidationError("Не удалось подобрать уникальное имя результата без перезаписи.")


def _write_exclusive(path: Path, data: bytes) -> None:
    # O_EXCL запрещает перезаписывать даже при гонке имени.
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_BINARY", 0)
    fd = os.open(str(path), flags, 0o644)
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(data)
    except Exception:
        # Файл создан нами эксклюзивно; не удаляем никакие прежде существовавшие файлы.
        raise


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="ProjectRPG: локальная генерация одного концепта SDXL Base 1.0 через утверждённый ComfyUI workflow."
    )
    parser.add_argument("--model", default=None, help="ID утверждённой модели из models.json (по умолчанию из preset).")
    parser.add_argument("--preset", default=None, help="Имя утверждённого preset (по умолчанию default_preset).")
    parser.add_argument("--asset-id", required=True, help="Уникальный идентификатор концепта, например mage_concept_001.")
    parser.add_argument("--category", required=True, help="Категория: characters, environments, icons или tests.")
    parser.add_argument("--positive-prompt", required=True, help="Положительный текстовый prompt.")
    parser.add_argument("--negative-prompt", default="", help="Negative prompt; пустая строка допустима.")
    parser.add_argument("--width", type=int, required=True, help="Ширина PNG: 512..1280, кратна 64.")
    parser.add_argument("--height", type=int, required=True, help="Высота PNG: 512..1280, кратна 64.")
    parser.add_argument("--seed", type=int, required=True, help="Seed (unsigned 64-bit).")
    parser.add_argument("--steps", type=int, default=None, help="Число шагов; по умолчанию из preset (25).")
    parser.add_argument("--cfg", type=float, default=None, help="CFG; по умолчанию из preset (6.5).")
    parser.add_argument("--timeout", type=float, default=900.0, help="Лимит ожидания задания, секунд (по умолчанию 900, максимум 1800).")
    parser.add_argument("--poll-interval", type=float, default=0.5, help="Интервал опроса истории/VRAM, секунд (0.1..10).")
    parser.add_argument("--dry-run", action="store_true", help="Только проверить конфиг/параметры и показать план, без обращения к API.")
    return parser


def main(argv: list[str] | None = None) -> int:
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except AttributeError:
        pass
    args = _build_parser().parse_args(argv)
    try:
        if not math.isfinite(args.timeout) or not (0 < args.timeout <= 1800):
            raise ValidationError("--timeout должен быть в диапазоне (0, 1800] секунд.")
        if not math.isfinite(args.poll_interval) or not (0.1 <= args.poll_interval <= 10):
            raise ValidationError("--poll-interval должен быть в диапазоне 0.1..10 секунд.")
        preset, model, models_cfg, presets_cfg = select_preset(args.model, args.preset)
        steps = preset["steps"] if args.steps is None else args.steps
        cfg = preset["cfg"] if args.cfg is None else args.cfg
        params = validate_parameters(
            preset=preset,
            models_cfg=models_cfg,
            presets_cfg=presets_cfg,
            asset_id=args.asset_id,
            category=args.category,
            positive_prompt=args.positive_prompt,
            negative_prompt=args.negative_prompt,
            width=args.width,
            height=args.height,
            seed=args.seed,
            steps=steps,
            cfg=cfg,
        )
        template_path = resolve_workflow_path(preset)
        template_bytes = template_path.read_bytes()
        template_sha = hashlib.sha256(template_bytes).hexdigest()
        template = load_template(template_path)
        now = utc_now()
        timestamp = now.strftime("%Y%m%dT%H%M%SZ")
        destination = (GENERATED_ROOT / params["category"]).resolve()
        if not destination.is_relative_to(GENERATED_ROOT.resolve()):
            raise ValidationError("Категория выводит за пределы generated/.")
        destination.mkdir(parents=True, exist_ok=True)
        # Итоговый файл будет иметь свой уникальный stem; внутренний префикс ComfyUI тоже уникален.
        planned_stem = f"{params['asset_id']}_{timestamp}_{uuid.uuid4().hex[:8]}"
        filename_prefix = f"ProjectRPG/{planned_stem}"
        workflow = render_workflow(template, model=model, params=params, filename_prefix=filename_prefix)
        canonical_workflow = json.dumps(workflow, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")
        workflow_instance_sha = sha256_bytes(canonical_workflow)
        print("ProjectRPG AI Art Generation Core 1.0 — локальный адаптер")
        print(f"Модель: {model['display_name']} ({model['checkpoint_filename']})")
        print(f"Preset: {args.preset or presets_cfg['default_preset']}; workflow: {template_path.relative_to(PROJECT_ROOT).as_posix()}")
        print(f"Параметры: {params['width']}x{params['height']}, steps={params['steps']}, cfg={params['cfg']}, seed={params['seed']}, sampler={params['sampler_name']}, scheduler={params['scheduler']}, denoise={params['denoise']}, batch_size=1")
        print(f"SHA-256 шаблона: {template_sha}")
        print(f"SHA-256 экземпляра workflow: {workflow_instance_sha}")
        if args.dry_run:
            print("DRY-RUN: локальный ComfyUI не вызывался, задание не ставилось.")
            print("PLANNED_FILE_PREFIX=" + filename_prefix)
            return 0

        client = ComfyClient()
        try:
            stats = client.get_system_stats(timeout=8.0)
            gpu_live = client.primary_nvidia_gpu(stats)
            object_info = client.get_object_info(timeout=30.0)
            validate_against_object_info(client=client, object_info=object_info, model=model, params=params)
            queue_before = client.get_queue(timeout=8.0)
        except ComfyConnectionError as exc:
            print(f"[ОШИБКА] {exc}", file=sys.stderr)
            return 3
        counts = client.queue_counts(queue_before)
        if counts["running"] or counts["pending"]:
            print(
                f"[ОШИБКА] Очередь ComfyUI занята (выполняется={counts['running']}, ожидает={counts['pending']}). "
                "Задание не отправлено; чужие задания не изменялись. Повторите после освобождения очереди.",
                file=sys.stderr,
            )
            return 4
        print(f"ComfyUI {stats['system'].get('comfyui_version')} доступен; GPU: {gpu_live.get('name')}; очередь пуста.")
        submitted_at_ms = int(time.time() * 1000)
        submitted_at_iso = iso_utc(utc_now())
        accepted = client.submit_prompt(workflow, timeout=30.0)
        prompt_id = accepted["prompt_id"]
        print(f"Задание принято: prompt_id={prompt_id}. Ожидаю завершение (лимит {args.timeout:.0f} с)...")
        result = client.wait_for_completion(
            prompt_id,
            timeout_seconds=args.timeout,
            poll_interval=args.poll_interval,
            submitted_at_ms=submitted_at_ms,
        )
        images = client.extract_png_images(result.history)
        if len(images) != 1:
            raise ComfyJobError(f"Ожидалось ровно одно PNG-изображение SaveImage, получено {len(images)}. Вывод не сохранён.")
        png_bytes = client.download_png(images[0])
        actual_width, actual_height = parse_png_dimensions(png_bytes)
        if (actual_width, actual_height) != (params["width"], params["height"]):
            raise ComfyJobError(
                f"PNG имеет размер {actual_width}x{actual_height}, хотя запрошено {params['width']}x{params['height']}."
            )
        # Финальная проверка GPU/статуса после генерации.
        stats_after = client.get_system_stats(timeout=8.0)
        gpu_after = client.primary_nvidia_gpu(stats_after)
        output_sha = sha256_bytes(png_bytes)
        completed_now = utc_now()
        timestamp = completed_now.strftime("%Y%m%dT%H%M%SZ")
        png_path, metadata_path, suffix = _unique_base(destination, params["asset_id"], timestamp)
        generation_seconds = result.generation_seconds
        if generation_seconds is None:
            generation_seconds = result.total_seconds
        if generation_seconds is None:
            raise ComfyJobError("ComfyUI не сообщил время выполнения; не могу записать generation_seconds.")
        metadata: dict[str, Any] = {
            "asset_id": params["asset_id"],
            "category": params["category"],
            "status": "CONCEPT",
            "model": model["checkpoint_filename"],
            "model_sha256": model["sha256"],
            "workflow": template_path.relative_to(PROJECT_ROOT).as_posix(),
            "workflow_sha256": template_sha,
            "positive_prompt": params["positive_prompt"],
            "negative_prompt": params["negative_prompt"],
            "seed": params["seed"],
            "steps": params["steps"],
            "cfg": params["cfg"],
            "sampler": params["sampler_name"],
            "scheduler": params["scheduler"],
            "width": params["width"],
            "height": params["height"],
            "generation_seconds": generation_seconds,
            "gpu": gpu_after.get("name"),
            "output_sha256": output_sha,
            "license_reference": model["license_reference"],
            "created_at": iso_utc(completed_now),
            # Дополнительные проверяемые атрибуты происхождения/метрик (не персональные данные).
            "comfyui_prompt_id": prompt_id,
            "comfyui_client_id": client.client_id,
            "comfyui_version": stats_after["system"].get("comfyui_version"),
            "pytorch_version": stats_after["system"].get("pytorch_version"),
            "python_version": str(stats_after["system"].get("python_version", "")).split()[0],
            "instantiated_workflow_sha256": workflow_instance_sha,
            "model_revision": model["revision"],
            "denoise": params["denoise"],
            "batch_size": params["batch_size"],
            "output_file": png_path.relative_to(PROJECT_ROOT).as_posix(),
            "output_bytes": len(png_bytes),
            "submitted_at": submitted_at_iso,
            "execution_started_at": ms_to_iso_utc(result.started_at_ms),
            "execution_completed_at": ms_to_iso_utc(result.completed_at_ms),
            "queue_wait_seconds": result.queue_wait_seconds,
            "total_seconds_from_submit_to_completion": result.total_seconds,
            "vram_total_bytes": result.vram_total_bytes,
            "vram_peak_used_bytes_sampled": result.vram_peak_used_bytes,
            "vram_average_used_bytes_sampled": result.vram_average_used_bytes,
            "vram_samples_count": len(result.vram_samples_used_bytes),
            "vram_sampling_interval_seconds": result.vram_sampling_interval_seconds,
            "vram_note": result.vram_note,
            "comfyui_output": images[0],
            "license_name": model["license"],
            "license_url": model["license_url"],
            "source_revision": model["revision"],
        }
        metadata_bytes = (json.dumps(metadata, ensure_ascii=False, indent=2) + "\n").encode("utf-8")
        _write_exclusive(png_path, png_bytes)
        _write_exclusive(metadata_path, metadata_bytes)
        print("ГОТОВО: локальная генерация завершена и PNG сохранён.")
        print("OUTPUT_PNG=" + str(png_path))
        print("OUTPUT_METADATA=" + str(metadata_path))
        print(f"RESOLUTION={actual_width}x{actual_height}")
        print(f"SEED={params['seed']}")
        print(f"QUEUE_WAIT_SECONDS={result.queue_wait_seconds}")
        print(f"GENERATION_SECONDS={generation_seconds}")
        print(f"TOTAL_SECONDS={result.total_seconds}")
        print(f"VRAM_PEAK_USED_BYTES_SAMPLED={result.vram_peak_used_bytes}")
        print(f"VRAM_AVERAGE_USED_BYTES_SAMPLED={result.vram_average_used_bytes}")
        print(f"OUTPUT_SHA256={output_sha}")
        print(f"PROMPT_ID={prompt_id}")
        return 0
    except ValidationError as exc:
        print(f"[ОШИБКА ПРОВЕРКИ] {exc}", file=sys.stderr)
        return 2
    except ComfyTimeoutError as exc:
        print(f"[ТАЙМАУТ] {exc}", file=sys.stderr)
        return 5
    except (ComfyAPIError, ComfyJobError, ComfyError) as exc:
        print(f"[ОШИБКА COMFYUI] {exc}", file=sys.stderr)
        return 5


if __name__ == "__main__":
    raise SystemExit(main())
