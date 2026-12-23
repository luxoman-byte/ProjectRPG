#!/usr/bin/env python3
"""Локальный стандартный HTTP-клиент ComfyUI для ProjectRPG.

Только стандартная библиотека Python. Единственный разрешённый адрес —
http://127.0.0.1:8188. Клиент не умеет подключаться к внешним URL, скачивать
модели, устанавливать узлы/пакеты, удалять чужие задания или прерывать их.
"""

from __future__ import annotations

import hashlib
import json
import math
import re
import socket
import struct
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from dataclasses import dataclass, field
from typing import Any, Callable


BASE_URL = "http://127.0.0.1:8188"
DEFAULT_HTTP_TIMEOUT = 10.0
MAX_JSON_RESPONSE_BYTES = 32 * 1024 * 1024
MAX_IMAGE_RESPONSE_BYTES = 128 * 1024 * 1024
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


class ComfyError(RuntimeError):
    """Базовая ошибка адаптера с понятным пользователю сообщением."""


class ComfyConnectionError(ComfyError):
    """ComfyUI недоступен по локальному адресу или оборвано соединение."""


class ComfyAPIError(ComfyError):
    """ComfyUI вернул ошибку HTTP/JSON или некорректный ответ."""


class ComfyJobError(ComfyError):
    """Задание ComfyUI завершилось ошибкой выполнения."""


class ComfyTimeoutError(ComfyError):
    """Ограниченное ожидание задания истекло; чужое/своё задание не отменяется."""


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    """Локальный API не должен перенаправлять клиента на другой адрес."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):  # noqa: D401
        return None


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_file(path: Path, chunk_size: int = 8 * 1024 * 1024) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(chunk_size), b""):
            digest.update(chunk)
    return digest.hexdigest()


def parse_png_dimensions(data: bytes) -> tuple[int, int]:
    """Проверяет базовую структуру PNG (signature + IHDR) и возвращает размер."""
    if len(data) < 33:
        raise ComfyAPIError("Получен слишком короткий файл: это не корректный PNG (возможно, HTML/ошибка).")
    if not data.startswith(PNG_SIGNATURE):
        hint = " Похоже на HTML/текст ошибки." if data.lstrip()[:1] in (b"<", b"{") else ""
        raise ComfyAPIError("Полученные данные не являются PNG." + hint)
    if data[8:16] != b"\x00\x00\x00\x0dIHDR":
        raise ComfyAPIError("В PNG отсутствует ожидаемый заголовок IHDR.")
    width, height = struct.unpack(">II", data[16:24])
    if width <= 0 or height <= 0 or width > 65535 or height > 65535:
        raise ComfyAPIError(f"Некорректные размеры PNG: {width}x{height}.")
    return width, height


@dataclass
class WaitResult:
    """Результат ограниченного ожидания конкретного prompt_id."""

    prompt_id: str
    history: dict[str, Any]
    submitted_at_ms: int | None
    started_at_ms: int | None
    completed_at_ms: int | None
    queue_wait_seconds: float | None
    generation_seconds: float | None
    total_seconds: float | None
    vram_total_bytes: int | None
    vram_samples_used_bytes: list[int] = field(default_factory=list)
    vram_peak_used_bytes: int | None = None
    vram_average_used_bytes: float | None = None
    vram_min_free_bytes: int | None = None
    vram_sampling_interval_seconds: float = 0.5
    vram_note: str = (
        "Оценка по периодическим GET /system_stats: used = vram_total - vram_free. "
        "Это не непрерывный аппаратный максимум; фактическое потребление зависит от шага и выгрузки модели."
    )


class ComfyClient:
    """Минимальный локальный клиент установленного ComfyUI 0.49.x."""

    def __init__(self, default_timeout: float = DEFAULT_HTTP_TIMEOUT) -> None:
        if default_timeout <= 0:
            raise ValueError("default_timeout должен быть больше нуля")
        self.default_timeout = float(default_timeout)
        # Пустой ProxyHandler: localhost-запросы не должны уходить в системный прокси.
        self._opener = urllib.request.build_opener(
            urllib.request.ProxyHandler({}),
            _NoRedirect(),
        )
        self.client_id = f"projectrpg-art-{uuid.uuid4().hex}"

    @staticmethod
    def _validate_path(path: str) -> str:
        if not isinstance(path, str) or not path.startswith("/") or path.startswith("//"):
            raise ValueError("Разрешены только локальные пути API, начинающиеся с одного '/'.")
        if "://" in path or "\r" in path or "\n" in path or "\\" in path:
            raise ValueError("Недопустимый локальный путь API.")
        path_only = path.split("?", 1)[0]
        if any(part == ".." for part in path_only.split("/")):
            raise ValueError("Переход на родительские сегменты пути API запрещён.")
        return path

    def _request_bytes(
        self,
        path: str,
        *,
        timeout: float | None = None,
        method: str = "GET",
        payload: dict[str, Any] | None = None,
        max_bytes: int = MAX_JSON_RESPONSE_BYTES,
    ) -> bytes:
        # BASE_URL — константа. Внешний адрес сюда подставить нельзя.
        url = BASE_URL + self._validate_path(path)
        timeout = self.default_timeout if timeout is None else float(timeout)
        if not math.isfinite(timeout) or timeout <= 0:
            raise ValueError("timeout должен быть положительным конечным числом")
        headers = {
            "User-Agent": "ProjectRPG-Art-Adapter/1.0",
            "Accept": "application/json, image/png",
        }
        data: bytes | None = None
        if payload is not None:
            method = "POST"
            data = json.dumps(payload, ensure_ascii=False, allow_nan=False).encode("utf-8")
            headers["Content-Type"] = "application/json; charset=utf-8"
        req = urllib.request.Request(url, data=data, headers=headers, method=method)
        try:
            with self._opener.open(req, timeout=timeout) as response:
                body = response.read(max_bytes + 1)
                if len(body) > max_bytes:
                    raise ComfyAPIError(f"Ответ {path} больше допустимого предела {max_bytes} байт.")
                return body
        except urllib.error.HTTPError as exc:
            try:
                detail = exc.read(8192).decode("utf-8", errors="replace").strip()
            except Exception:
                detail = ""
            detail = re.sub(r"\s+", " ", detail)[:600]
            raise ComfyAPIError(
                f"ComfyUI вернул HTTP {exc.code} для {path}."
                + (f" Ответ: {detail}" if detail else "")
            ) from exc
        except (urllib.error.URLError, socket.timeout, TimeoutError, ConnectionError, OSError) as exc:
            reason = getattr(exc, "reason", exc)
            raise ComfyConnectionError(
                "ComfyUI недоступен по http://127.0.0.1:8188. "
                "Запустите tools\\Start_ComfyUI.bat и дождитесь готовности сервера. "
                f"Техническая причина: {reason}"
            ) from exc

    def _get_json(self, path: str, *, timeout: float | None = None) -> Any:
        raw = self._request_bytes(path, timeout=timeout)
        try:
            return json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            raise ComfyAPIError(f"ComfyUI вернул не-JSON ответ на {path}: {exc}") from exc

    def get_system_stats(self, timeout: float | None = None) -> dict[str, Any]:
        result = self._get_json("/system_stats", timeout=timeout)
        if not isinstance(result, dict) or not isinstance(result.get("system"), dict):
            raise ComfyAPIError("Некорректный ответ /system_stats: нет system.")
        if not isinstance(result.get("devices"), list):
            raise ComfyAPIError("Некорректный ответ /system_stats: нет devices.")
        return result

    def get_object_info(self, timeout: float | None = None) -> dict[str, Any]:
        result = self._get_json("/object_info", timeout=timeout if timeout is not None else 30.0)
        if not isinstance(result, dict) or len(result) < 2:
            raise ComfyAPIError("Некорректный или пустой ответ /object_info.")
        return result

    def get_queue(self, timeout: float | None = None) -> dict[str, Any]:
        result = self._get_json("/queue", timeout=timeout)
        if (
            not isinstance(result, dict)
            or not isinstance(result.get("queue_running"), list)
            or not isinstance(result.get("queue_pending"), list)
        ):
            raise ComfyAPIError("Некорректный ответ /queue: нет списков queue_running/queue_pending.")
        return result

    @staticmethod
    def queue_counts(queue: dict[str, Any]) -> dict[str, int]:
        return {
            "running": len(queue.get("queue_running", [])),
            "pending": len(queue.get("queue_pending", [])),
        }

    def primary_nvidia_gpu(self, stats: dict[str, Any] | None = None) -> dict[str, Any]:
        stats = self.get_system_stats() if stats is None else stats
        devices = stats.get("devices", [])
        for device in devices:
            if (
                isinstance(device, dict)
                and device.get("type") == "cuda"
                and "NVIDIA" in str(device.get("name", "")).upper()
            ):
                return device
        found = ", ".join(str(d.get("name", "?")) for d in devices if isinstance(d, dict)) or "нет устройств"
        raise ComfyError(
            "NVIDIA CUDA-устройство не обнаружено через /system_stats. "
            f"Сервис сообщает: {found}. Это может быть CPU fallback или неверная сборка; генерация не запускается."
        )

    def gpu_info(self) -> dict[str, Any]:
        stats = self.get_system_stats()
        gpu = self.primary_nvidia_gpu(stats)
        return {
            "comfyui_version": stats["system"].get("comfyui_version"),
            "python_version": stats["system"].get("python_version"),
            "pytorch_version": stats["system"].get("pytorch_version"),
            "deploy_environment": stats["system"].get("deploy_environment"),
            "name": gpu.get("name"),
            "type": gpu.get("type"),
            "index": gpu.get("index"),
            "vram_total_bytes": int(gpu.get("vram_total", 0)),
            "vram_free_bytes": int(gpu.get("vram_free", 0)),
        }

    def list_checkpoints(self, object_info: dict[str, Any] | None = None) -> list[str]:
        info = self.get_object_info() if object_info is None else object_info
        try:
            choices = info["CheckpointLoaderSimple"]["input"]["required"]["ckpt_name"][0]
        except (KeyError, IndexError, TypeError) as exc:
            raise ComfyAPIError("В /object_info не найдена схема CheckpointLoaderSimple.ckpt_name.") from exc
        if not isinstance(choices, list):
            raise ComfyAPIError("Неожиданный формат списка checkpoint-моделей.")
        return [str(item) for item in choices]

    @staticmethod
    def _validate_prompt_id(prompt_id: str) -> str:
        if not isinstance(prompt_id, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,128}", prompt_id):
            raise ValueError("Недопустимый идентификатор prompt_id.")
        return prompt_id

    def get_history(self, prompt_id: str, timeout: float | None = None) -> dict[str, Any]:
        prompt_id = self._validate_prompt_id(prompt_id)
        result = self._get_json(f"/history/{urllib.parse.quote(prompt_id)}", timeout=timeout)
        if not isinstance(result, dict):
            raise ComfyAPIError("Некорректный ответ /history/{prompt_id}.")
        return result

    def submit_prompt(self, workflow: dict[str, Any], timeout: float | None = None) -> dict[str, Any]:
        if not isinstance(workflow, dict) or not workflow:
            raise ValueError("workflow должен быть непустым API-объектом.")
        payload = {"prompt": workflow, "client_id": self.client_id}
        raw = self._request_bytes("/prompt", method="POST", payload=payload, timeout=timeout or 30.0)
        try:
            result = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            raise ComfyAPIError(f"ComfyUI вернул не-JSON ответ на /prompt: {exc}") from exc
        if not isinstance(result, dict):
            raise ComfyAPIError("Некорректный ответ /prompt.")
        if result.get("error") or result.get("node_errors"):
            detail = json.dumps(
                {"error": result.get("error"), "node_errors": result.get("node_errors")},
                ensure_ascii=False,
            )[:1600]
            raise ComfyAPIError("ComfyUI отклонил workflow: " + detail)
        prompt_id = result.get("prompt_id")
        if not isinstance(prompt_id, str) or not prompt_id:
            raise ComfyAPIError("ComfyUI не вернул prompt_id после постановки задания.")
        return result

    def _download_view_image(self, filename: str, subfolder: str, timeout: float = 60.0) -> bytes:
        if not isinstance(filename, str) or not filename or not filename.lower().endswith(".png"):
            raise ValueError("Ожидается имя PNG-файла из истории ComfyUI.")
        if "/" in filename or "\\" in filename or ".." in filename:
            raise ValueError("Имя файла изображения содержит недопустимую путь-подобную часть.")
        if not isinstance(subfolder, str) or ".." in subfolder.replace("\\", "/").split("/"):
            raise ValueError("Недопустимая подпапка изображения.")
        query = urllib.parse.urlencode({"filename": filename, "subfolder": subfolder, "type": "output"})
        data = self._request_bytes(
            "/view?" + query,
            timeout=timeout,
            max_bytes=MAX_IMAGE_RESPONSE_BYTES,
        )
        parse_png_dimensions(data)
        return data

    def extract_png_images(self, history_entry: dict[str, Any]) -> list[dict[str, str]]:
        """Возвращает только PNG-выходы SaveImage из истории конкретного prompt_id."""
        outputs = history_entry.get("outputs")
        if not isinstance(outputs, dict):
            raise ComfyJobError("В истории задания нет outputs.")
        images: list[dict[str, str]] = []
        for node_id, node_output in outputs.items():
            if not isinstance(node_output, dict):
                continue
            for item in node_output.get("images", []) or []:
                if not isinstance(item, dict):
                    continue
                filename = item.get("filename")
                subfolder = item.get("subfolder", "")
                output_type = item.get("type")
                if (
                    isinstance(filename, str)
                    and filename.lower().endswith(".png")
                    and output_type == "output"
                ):
                    images.append({"node_id": str(node_id), "filename": filename, "subfolder": str(subfolder or ""), "type": "output"})
        return images

    def download_png(self, image_info: dict[str, str]) -> bytes:
        if not isinstance(image_info, dict):
            raise ValueError("image_info должен быть словарём из истории задания.")
        return self._download_view_image(
            str(image_info.get("filename", "")),
            str(image_info.get("subfolder", "")),
        )

    @staticmethod
    def _extract_execution_times(messages: Any) -> tuple[int | None, int | None, str | None, dict[str, Any] | None]:
        start_ms: int | None = None
        success_ms: int | None = None
        terminal: str | None = None
        error_data: dict[str, Any] | None = None
        if not isinstance(messages, list):
            return start_ms, success_ms, terminal, error_data
        for item in messages:
            if not isinstance(item, (list, tuple)) or len(item) < 2:
                continue
            event, data = item[0], item[1]
            if not isinstance(data, dict):
                continue
            ts = data.get("timestamp")
            if not isinstance(ts, int):
                continue
            if event == "execution_start":
                start_ms = ts
            elif event == "execution_success":
                success_ms = ts
            elif event in ("execution_error", "execution_interrupted"):
                terminal = str(event)
                error_data = data
        return start_ms, success_ms, terminal, error_data

    def wait_for_completion(
        self,
        prompt_id: str,
        *,
        timeout_seconds: float = 900.0,
        poll_interval: float = 0.5,
        submitted_at_ms: int | None = None,
        on_vram_sample: Callable[[float, int, int], None] | None = None,
    ) -> WaitResult:
        prompt_id = self._validate_prompt_id(prompt_id)
        if not math.isfinite(timeout_seconds) or timeout_seconds <= 0 or timeout_seconds > 3600:
            raise ValueError("timeout_seconds должен быть в диапазоне (0, 3600].")
        if poll_interval < 0.1 or poll_interval > 30:
            raise ValueError("poll_interval должен быть в диапазоне [0.1, 30] секунд.")
        wall_start = time.time()
        deadline = time.monotonic() + timeout_seconds
        samples_used: list[int] = []
        vram_total: int | None = None
        min_free: int | None = None
        last_stats_error: str | None = None
        while True:
            try:
                history = self.get_history(prompt_id, timeout=min(5.0, max(0.5, deadline - time.monotonic())))
            except ComfyConnectionError as exc:
                last_stats_error = str(exc)
                history = {}
            entry = history.get(prompt_id) if isinstance(history, dict) else None
            if isinstance(entry, dict):
                status = entry.get("status") if isinstance(entry.get("status"), dict) else {}
                start_ms, success_ms, terminal, error_data = self._extract_execution_times(status.get("messages"))
                if terminal == "execution_interrupted":
                    raise ComfyJobError(f"Задание {prompt_id} было прервано (execution_interrupted).")
                if terminal == "execution_error" or status.get("status_str") == "error":
                    message = "неизвестная ошибка"
                    if isinstance(error_data, dict):
                        message = str(error_data.get("exception_message") or error_data.get("exception_type") or message)
                    raise ComfyJobError(f"ComfyUI сообщил ошибку выполнения задания {prompt_id}: {message}")
                done = bool(status.get("completed")) or status.get("status_str") == "success" or bool(entry.get("outputs"))
                if done:
                    completed_ms = success_ms or int(time.time() * 1000)
                    # Финальный снимок памяти: модель может оставаться в кэше и после выполнения.
                    try:
                        stats = self.get_system_stats(timeout=max(1.0, min(3.0, deadline - time.monotonic())))
                        gpu = self.primary_nvidia_gpu(stats)
                        total = int(gpu.get("vram_total", 0))
                        free = int(gpu.get("vram_free", 0))
                        if total > 0 and 0 <= free <= total:
                            vram_total = total
                            min_free = free if min_free is None else min(min_free, free)
                            used = total - free
                            samples_used.append(used)
                            if on_vram_sample:
                                on_vram_sample(time.time(), used, free)
                    except ComfyError:
                        pass
                    generation_seconds: float | None = None
                    queue_wait_seconds: float | None = None
                    if start_ms is not None and success_ms is not None and success_ms >= start_ms:
                        generation_seconds = round((success_ms - start_ms) / 1000.0, 3)
                    if submitted_at_ms is not None and start_ms is not None and start_ms >= submitted_at_ms:
                        queue_wait_seconds = round((start_ms - submitted_at_ms) / 1000.0, 3)
                    total_seconds = round(time.time() - (submitted_at_ms / 1000.0 if submitted_at_ms else wall_start), 3)
                    peak = max(samples_used) if samples_used else None
                    average = round(sum(samples_used) / len(samples_used), 1) if samples_used else None
                    return WaitResult(
                        prompt_id=prompt_id,
                        history=entry,
                        submitted_at_ms=submitted_at_ms,
                        started_at_ms=start_ms,
                        completed_at_ms=success_ms or completed_ms,
                        queue_wait_seconds=queue_wait_seconds,
                        generation_seconds=generation_seconds,
                        total_seconds=total_seconds,
                        vram_total_bytes=vram_total,
                        vram_samples_used_bytes=samples_used,
                        vram_peak_used_bytes=peak,
                        vram_average_used_bytes=average,
                        vram_min_free_bytes=min_free,
                        vram_sampling_interval_seconds=poll_interval,
                    )
            # Память измеряем периодически, пока задание ещё не попало в history.
            try:
                remaining = deadline - time.monotonic()
                stats = self.get_system_stats(timeout=max(0.5, min(3.0, remaining)))
                gpu = self.primary_nvidia_gpu(stats)
                total = int(gpu.get("vram_total", 0))
                free = int(gpu.get("vram_free", 0))
                if total > 0 and 0 <= free <= total:
                    vram_total = total
                    min_free = free if min_free is None else min(min_free, free)
                    used = total - free
                    samples_used.append(used)
                    if on_vram_sample:
                        on_vram_sample(time.time(), used, free)
                last_stats_error = None
            except ComfyError as exc:
                last_stats_error = str(exc)
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                extra = f" Последняя ошибка связи: {last_stats_error}" if last_stats_error else ""
                raise ComfyTimeoutError(
                    f"Не дождались завершения prompt_id={prompt_id} за {timeout_seconds:.0f} с. "
                    "Задание не удалялось и не прерывалось; проверьте /queue и /history позже." + extra
                )
            time.sleep(min(poll_interval, remaining))


__all__ = [
    "BASE_URL",
    "ComfyClient",
    "ComfyError",
    "ComfyConnectionError",
    "ComfyAPIError",
    "ComfyJobError",
    "ComfyTimeoutError",
    "WaitResult",
    "parse_png_dimensions",
    "sha256_bytes",
    "sha256_file",
]
