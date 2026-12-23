#!/usr/bin/env python3
"""ProjectRPG Playable Prototype 0.1 — Wave3 QA orchestrator.

Runs, sequentially and without installing anything:
1. real Godot 4.8 headless acceptance suite (client/tests/qa_headless.gd);
2. Godot type-check pass over every game GDScript;
3. optional-but-default real-renderer supplemental suite (qa_graphical.gd);
4. read-only validation of the ten mandated rendered PNGs;
5. PLAY_GAME.bat built-in --smoke-test.

Writes only logs and summary under generated/reports/prototype_0_1/qa*.
The normal graphical launcher branch is smoke-tested separately because it
creates a user-visible desktop window.
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import struct
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CLIENT = ROOT / "client"
REPORTS = ROOT / "generated" / "reports" / "prototype_0_1"
SCREENSHOTS = ROOT / "screenshots" / "prototype_0_1"
DEFAULT_GODOT = r"C:\GameDev\Tools\Godot\Godot_v4.8-stable_win64_console.exe"
REQUIRED_PNGS = [
    "01_START_105.png",
    "02_START_NO_HUD.png",
    "03_PLAYER_090.png",
    "04_PLAYER_120.png",
    "05_NEAR_WATER.png",
    "06_NEAR_PORTAL.png",
    "07_PORTAL_DIALOG.png",
    "08_COLLISION_DEBUG.png",
    "09_CAMERA_DEBUG.png",
    "10_MOVEMENT.png",
]


def _now() -> str:
    return dt.datetime.now(dt.timezone.utc).astimezone().isoformat(timespec="seconds")


def _godot() -> Path:
    raw = os.environ.get("GODOT_BIN", DEFAULT_GODOT)
    path = Path(raw)
    if not path.is_file():
        raise SystemExit(f"Godot console executable not found: {path} (set GODOT_BIN)")
    return path


def _run(cmd: list[str], log_name: str, timeout: float) -> dict:
    REPORTS.mkdir(parents=True, exist_ok=True)
    log_path = REPORTS / log_name
    started = time.monotonic()
    timed_out = False
    try:
        with log_path.open("wb") as log_file:
            completed = subprocess.run(
                cmd, cwd=str(ROOT), stdout=log_file, stderr=subprocess.STDOUT,
                timeout=timeout, check=False,
            )
        exit_code = completed.returncode
    except subprocess.TimeoutExpired:
        timed_out = True
        exit_code = -999
    return {
        "command": [str(x) for x in cmd],
        "exit_code": exit_code,
        "timed_out": timed_out,
        "elapsed_seconds": round(time.monotonic() - started, 2),
        "log": str(log_path.relative_to(ROOT)).replace("\\", "/"),
    }


def _load_json(path: Path) -> dict | None:
    try:
        return json.loads(path.read_text(encoding="utf-8-sig"))
    except (OSError, ValueError):
        return None


def validate_pngs() -> dict:
    found = sorted(SCREENSHOTS.glob("*.png")) if SCREENSHOTS.is_dir() else []
    files = []
    missing = []
    bad = []
    by_name = {p.name: p for p in found}
    for name in REQUIRED_PNGS:
        if name not in by_name:
            missing.append(name)
    for path in found:
        data = path.read_bytes()
        width = height = None
        error = None
        if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
            error = "invalid PNG signature/IHDR"
        else:
            width, height = struct.unpack(">II", data[16:24])
            if (width, height) != (1280, 720):
                error = f"wrong dimensions {width}x{height}"
        item = {
            "file": path.name,
            "width": width,
            "height": height,
            "bytes": len(data),
            "sha256": hashlib.sha256(data).hexdigest(),
            "mandated": path.name in REQUIRED_PNGS,
            "error": error,
        }
        files.append(item)
        if error:
            bad.append({path.name: error})
    manifest_path = SCREENSHOTS / "capture_manifest.json"
    manifest = _load_json(manifest_path) if manifest_path.is_file() else None
    manifest_images = manifest.get("images", []) if isinstance(manifest, dict) else []
    manifest_names = {Path(str(x.get("file", ""))).name for x in manifest_images if isinstance(x, dict)}
    manifest_missing = [n for n in REQUIRED_PNGS if n not in manifest_names]
    ok = not missing and not bad and manifest is not None and not manifest_missing
    return {
        "ok": ok,
        "required_count": len(REQUIRED_PNGS),
        "missing_required": missing,
        "bad": bad,
        "extra_pngs_allowed_and_observed": [p.name for p in found if p.name not in REQUIRED_PNGS],
        "total_png_count": len(found),
        "capture_manifest_present": manifest is not None,
        "capture_manifest_missing_required": manifest_missing,
        "files": files,
    }


def typecheck(godot: Path) -> dict:
    scripts = sorted((CLIENT / "scripts").rglob("*.gd"))
    log_path = REPORTS / "qa_typecheck.log"
    REPORTS.mkdir(parents=True, exist_ok=True)
    checked = []
    failed = []
    started = time.monotonic()
    with log_path.open("w", encoding="utf-8") as log:
        for script in scripts:
            rel = script.relative_to(CLIENT).as_posix()
            res = "res://" + rel
            try:
                proc = subprocess.run(
                    [str(godot), "--headless", "--path", str(CLIENT), "--check-only", "--script", res],
                    cwd=str(ROOT), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                    timeout=20, check=False,
                )
                out = proc.stdout.decode("utf-8", errors="replace").strip()
                code = proc.returncode
                bad_output = any(x in out for x in ("SCRIPT ERROR", "Parse Error", "Failed to load"))
            except subprocess.TimeoutExpired:
                out = "TIMEOUT"
                code = -999
                bad_output = True
            checked.append(res)
            log.write(f"=== {res} | exit={code} ===\n{out}\n")
            if code != 0 or bad_output:
                failed.append({"script": res, "exit_code": code})
    result = {
        "ok": not failed and len(checked) > 0,
        "checked_count": len(checked),
        "scripts": checked,
        "failed": failed,
        "elapsed_seconds": round(time.monotonic() - started, 2),
        "log": "generated/reports/prototype_0_1/qa_typecheck.log",
    }
    (REPORTS / "qa_typecheck_summary.json").write_text(
        json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--skip-graphical", action="store_true", help="skip the real-renderer supplemental suite")
    parser.add_argument("--skip-typecheck", action="store_true")
    parser.add_argument("--skip-launcher", action="store_true")
    args = parser.parse_args()
    godot = _godot()
    started_at = _now()
    sections: dict[str, dict] = {}
    notes: list[str] = []

    try:
        version = subprocess.run([str(godot), "--version"], capture_output=True, text=True, timeout=15, check=False)
        godot_version = version.stdout.strip()
    except Exception as exc:  # pragma: no cover - environment error
        godot_version = f"UNKNOWN: {exc}"

    sections["headless"] = _run(
        [str(godot), "--headless", "--path", str(CLIENT), "-s", "res://tests/qa_headless.gd"],
        "qa_headless_run.log", 180.0,
    )
    headless_report = _load_json(REPORTS / "qa_headless_report.json")
    if headless_report is None:
        sections["headless"]["report_error"] = "qa_headless_report.json missing/invalid"
    elif sections["headless"]["exit_code"] != 0:
        sections["headless"]["report_counts"] = headless_report.get("counts", {})

    if not args.skip_typecheck:
        sections["typecheck"] = typecheck(godot)

    if not args.skip_graphical:
        sections["graphical"] = _run(
            [str(godot), "--path", str(CLIENT), "--rendering-method", "gl_compatibility",
             "--resolution", "1280x720", "-s", "res://tests/qa_graphical.gd"],
            "qa_graphical_run.log", 90.0,
        )
        graphical_report = _load_json(REPORTS / "qa_graphical_report.json")
        if graphical_report is not None:
            sections["graphical"]["report_counts"] = graphical_report.get("counts", {})
        else:
            sections["graphical"]["report_error"] = "qa_graphical_report.json missing/invalid"

    sections["artifacts"] = validate_pngs()

    if not args.skip_launcher:
        launcher = ROOT / "PLAY_GAME.bat"
        if launcher.is_file():
            sections["launcher_smoke_test"] = _run(
                ["cmd.exe", "/d", "/c", str(launcher), "--smoke-test"],
                "qa_launcher_smoke.log", 45.0,
            )
        else:
            sections["launcher_smoke_test"] = {"ok": False, "error": "PLAY_GAME.bat missing"}

    gui_smoke = _load_json(REPORTS / "qa_launcher_gui_smoke.json")
    if isinstance(gui_smoke, dict):
        sections["launcher_gui_smoke_manual_evidence"] = gui_smoke
        if gui_smoke.get("exact_title_match") is False:
            notes.append(
                "Normal PLAY_GAME.bat GUI smoke: game window title observed as "
                f"'{gui_smoke.get('main_window_title')}', not the exact configured title "
                f"'{gui_smoke.get('expected_title')}'. Godot appends ' (DEBUG)' in project debug mode."
            )
    else:
        notes.append("Normal graphical PLAY_GAME.bat smoke was not run/recorded; only --smoke-test is in this orchestrator.")
        notes.append("Independent visual/art review of rendered PNGs is outside this automated suite.")

    hb = _load_json(REPORTS / "qa_headless_report.json") or {}
    gb = _load_json(REPORTS / "qa_graphical_report.json") or {}
    combined_tests = list(hb.get("tests", [])) + list(gb.get("tests", []))
    counts: dict[str, int] = {}
    for test in combined_tests:
        status = str(test.get("status", "UNKNOWN"))
        counts[status] = counts.get(status, 0) + 1

    failures: list[str] = []
    if sections["headless"].get("exit_code") != 0:
        failures.append("headless suite exit != 0")
    if "typecheck" in sections and not sections["typecheck"].get("ok"):
        failures.append("typecheck failed")
    if "graphical" in sections:
        if sections["graphical"].get("exit_code") != 0:
            failures.append("graphical supplemental suite exit != 0")
    if not sections["artifacts"].get("ok"):
        failures.append("PNG artifact validation failed")
    if "launcher_smoke_test" in sections:
        if sections["launcher_smoke_test"].get("exit_code") != 0:
            failures.append("PLAY_GAME.bat --smoke-test failed")

    summary = {
        "suite": "ProjectRPG Playable Prototype 0.1 / Wave3 automated QA",
        "status": "PASS" if not failures else "FAIL",
        "notes": notes,
        "failures": failures,
        "started_at": started_at,
        "finished_at": _now(),
        "godot": {"executable": str(godot), "version": godot_version},
        "counts": {"tests_combined": len(combined_tests), "by_status": counts},
        "sections": sections,
        "headless_report": "generated/reports/prototype_0_1/qa_headless_report.json",
        "graphical_report": "generated/reports/prototype_0_1/qa_graphical_report.json",
        "typecheck_summary": "generated/reports/prototype_0_1/qa_typecheck_summary.json",
    }
    REPORTS.mkdir(parents=True, exist_ok=True)
    report_path = REPORTS / "qa_report.json"
    report_path.write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps({
        "status": summary["status"], "failures": failures, "notes": notes,
        "counts": summary["counts"], "report": str(report_path),
    }, ensure_ascii=False, indent=2))
    return 0 if not failures else 1


if __name__ == "__main__":
    sys.exit(main())
