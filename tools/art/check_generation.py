#!/usr/bin/env python3
"""Read-only предполётная проверка локальной SDXL-генерации ProjectRPG.

Проверяет ComfyUI, NVIDIA CUDA-устройство, объектный каталог, наличие разрешённого
checkpoint, sampler/scheduler, шаблон workflow и очередь. НЕ отправляет задание,
не загружает модель, не меняет файлы/настройки и не устанавливает зависимости.
"""

from __future__ import annotations

import json
import sys
from typing import Any

from comfy_client import (
    ComfyAPIError,
    ComfyClient,
    ComfyConnectionError,
    ComfyError,
    parse_png_dimensions,
)
from generate_image import (
    ALLOWED_NODE_CLASSES,
    GENERATED_ROOT,
    ValidationError,
    load_models_config,
    load_template,
    render_workflow,
    resolve_workflow_path,
    select_preset,
    sha256_bytes,
    validate_against_object_info,
    validate_parameters,
)


def _mib(value: int | float) -> str:
    return f"{value / (1024 * 1024):.1f} MiB"


def main() -> int:
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except AttributeError:
        pass
    print("=== ProjectRPG: проверка готовности локальной генерации ===")
    try:
        client = ComfyClient()
        stats = client.get_system_stats(timeout=8.0)
        gpu = client.primary_nvidia_gpu(stats)
        gpu_info = client.gpu_info()
        system = stats["system"]
        print(f"[OK] ComfyUI {system.get('comfyui_version')} доступен: {client.gpu_info()['deploy_environment']}")
        print(f"[OK] Python сборки: {str(system.get('python_version', '')).split()[0]}; PyTorch: {system.get('pytorch_version')}")
        print(f"[OK] GPU: {gpu.get('name')}")
        print(f"     Тип: {gpu.get('type')}; VRAM всего: {_mib(gpu_info['vram_total_bytes'])}; свободно сейчас: {_mib(gpu_info['vram_free_bytes'])}")
        if gpu.get("type") != "cuda" or "NVIDIA" not in str(gpu.get("name", "")).upper():
            raise ValidationError("Устройство не является NVIDIA CUDA; CPU fallback не считается готовностью.")
        pytorch_version = str(system.get("pytorch_version", ""))
        if "+cu" not in pytorch_version.lower():
            raise ValidationError(f"PyTorch не выглядит CUDA-сборкой: {pytorch_version!r}.")

        preset_cfg = client.get_object_info(timeout=30.0)
        models_cfg = load_models_config()
        preset, model, _, presets_cfg = select_preset(None, None)
        missing_nodes = sorted(c for c in ALLOWED_NODE_CLASSES if c not in preset_cfg)
        if missing_nodes:
            raise ValidationError("В /object_info отсутствуют стандартные узлы: " + ", ".join(missing_nodes))
        print(f"[OK] /object_info: {len(preset_cfg)} узлов; все 6 разрешённых классов присутствуют.")

        checkpoints = client.list_checkpoints(preset_cfg)
        print("[OK] CheckpointLoaderSimple предлагает: " + (", ".join(checkpoints) if checkpoints else "ничего"))
        approved = [m["checkpoint_filename"] for m in models_cfg["models"] if m.get("approved") is True and m["checkpoint_filename"] in checkpoints]
        if model["checkpoint_filename"] not in approved:
            raise ValidationError(
                f"Утверждённая модель {model['checkpoint_filename']} не найдена в списке CheckpointLoaderSimple."
            )
        print(f"[OK] Утверждённая модель обнаружена: {model['display_name']} ({model['checkpoint_filename']})")
        unknown = sorted(set(checkpoints) - {m["checkpoint_filename"] for m in models_cfg["models"]})
        if unknown:
            print("[ПРЕДУПРЕЖДЕНИЕ] Не утверждённые реестром checkpoint-файлы (не будут использоваться адаптером): " + ", ".join(unknown))

        sampler_fields = preset_cfg["KSampler"]["input"]["required"]
        samplers = sampler_fields["sampler_name"][0]
        schedulers = sampler_fields["scheduler"][0]
        if preset["sampler_name"] not in samplers:
            raise ValidationError(f"Sampler {preset['sampler_name']} не найден в установленном ComfyUI.")
        if preset["scheduler"] not in schedulers:
            raise ValidationError(f"Scheduler {preset['scheduler']} не найден в установленном ComfyUI.")
        print(f"[OK] KSampler: sampler={preset['sampler_name']} и scheduler={preset['scheduler']} поддерживаются установленной версией.")

        # Проверка реального шаблона с нейтральными параметрами. Ничего не отправляется в очередь.
        probe = validate_parameters(
            preset=preset,
            models_cfg=models_cfg,
            presets_cfg=presets_cfg,
            asset_id="preflight_probe",
            category="tests",
            positive_prompt="preflight validation only",
            negative_prompt="no submission",
            width=768,
            height=768,
            seed=0,
            steps=preset["steps"],
            cfg=preset["cfg"],
        )
        validate_against_object_info(client=client, object_info=preset_cfg, model=model, params=probe)
        template_path = resolve_workflow_path(preset)
        template_bytes = template_path.read_bytes()
        template = load_template(template_path)
        rendered = render_workflow(
            template,
            model=model,
            params=probe,
            filename_prefix="ProjectRPG/preflight_validation_only",
        )
        rendered_sha = sha256_bytes(
            json.dumps(rendered, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")
        )
        print(
            f"[OK] Утверждённый workflow {template_path.relative_to(GENERATED_ROOT.parent).as_posix()} "
            f"содержит только 6 стандартных узлов; SHA-256 шаблона: {sha256_bytes(template_bytes)}"
        )
        print(f"     Пробная подстановка параметров успешна; SHA-256 экземпляра: {rendered_sha}")
        print("     Workflow НЕ отправлен; значение sha относится только к локальной проверке.")

        queue = client.get_queue(timeout=8.0)
        counts = client.queue_counts(queue)
        print(f"[OK] /queue доступен: выполняется={counts['running']}, ожидает={counts['pending']}.")
        if counts["running"] or counts["pending"]:
            print("[ЗАНЯТО] Очередь не пуста; адаптер не будет отправлять задание или менять чужие. Повторите позже.")
            return 4

        missing_dirs = []
        for rel in ("", "characters", "environments", "icons", "tests", "reports"):
            path = GENERATED_ROOT / rel if rel else GENERATED_ROOT
            if not path.is_dir():
                missing_dirs.append(str(path))
        if missing_dirs:
            raise ValidationError("Нет каталогов результатов: " + "; ".join(missing_dirs))
        print(f"[OK] Каталоги черновиков существуют: {GENERATED_ROOT}")
        print("ГОТОВНОСТЬ ПОДТВЕРЖДЕНА: сервис, NVIDIA CUDA, модель, workflow и очередь проверены.")
        print("Это проверка готовности, НЕ факт выполнения генерации; само задание не отправлялось.")
        return 0
    except ComfyConnectionError as exc:
        print(f"[ОШИБКА] {exc}", file=sys.stderr)
        return 3
    except (ValidationError, ComfyAPIError, ComfyError) as exc:
        print(f"[ОШИБКА] {exc}", file=sys.stderr)
        return 1
    except Exception as exc:  # неожиданный локальный сбой — не выдавать за готовность
        print(f"[ОШИБКА] Неожиданный сбой проверки: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
