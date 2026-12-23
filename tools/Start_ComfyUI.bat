@echo off
setlocal EnableExtensions
chcp 65001 >nul
title ProjectRPG - ComfyUI Portable NVIDIA

rem ProjectRPG: owner-friendly local launcher for the unmodified portable NVIDIA package.
rem No downloads, updates, PATH changes, services, firewall rules or global settings.

set "COMFY_ROOT=C:\GameDev\Tools\ComfyUI"
set "COMFY_PY=%COMFY_ROOT%\python_embeded\python.exe"
set "COMFY_MAIN=%COMFY_ROOT%\ComfyUI\main.py"
set "COMFY_URL=http://127.0.0.1:8188"
set "PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "PYTHONUNBUFFERED=1"

echo.
echo ProjectRPG - ComfyUI Portable NVIDIA (только локальный запуск)
echo.

if not exist "%COMFY_PY%" goto missing_python
if not exist "%COMFY_MAIN%" goto missing_main
if not exist "%PS_EXE%" goto missing_powershell

rem If the standard local endpoint already responds as ComfyUI, never start a second copy.
"%PS_EXE%" -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "try { $s = Invoke-RestMethod -Uri 'http://127.0.0.1:8188/system_stats' -TimeoutSec 2 -ErrorAction Stop; if ($null -ne $s.system -and $null -ne $s.devices) { exit 0 } else { exit 2 } } catch { exit 1 }"
set "ALREADY_RC=%ERRORLEVEL%"
if "%ALREADY_RC%"=="0" goto already_running
if "%ALREADY_RC%"=="2" goto foreign_service

rem A non-ComfyUI listener on the port is also a conflict; do not start or stop other processes.
"%PS_EXE%" -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "try { if (Get-NetTCPConnection -State Listen -LocalPort 8188 -ErrorAction Stop) { exit 0 } else { exit 1 } } catch { exit 1 }"
if not errorlevel 1 goto port_busy

echo Запускаю официальную NVIDIA-сборку ComfyUI...
echo Адрес только для этого компьютера: %COMFY_URL%
echo Окно должно оставаться открытым. Остановка: Ctrl+C или закрыть это окно.
echo Модели, обновления и партнёрские сетевые узлы этим запуском не подключаются.
echo.

pushd "%COMFY_ROOT%" >nul
"%COMFY_PY%" -s "%COMFY_MAIN%" --windows-standalone-build --disable-auto-launch --listen 127.0.0.1 --port 8188 --offline
set "COMFY_RC=%ERRORLEVEL%"
popd >nul

if not "%COMFY_RC%"=="0" goto run_failed
echo.
echo ComfyUI штатно завершён.
exit /b 0

:already_running
echo [Информация] ComfyUI уже работает: %COMFY_URL%
echo Вторая копия не запускалась. Откройте этот адрес в браузере.
exit /b 0

:foreign_service
echo [ОШИБКА] На 127.0.0.1:8188 отвечает не ComfyUI или ответ неполный.
echo Запуск остановлен, чтобы не создать конфликт. Другие процессы не изменялись.
goto fail

:port_busy
echo [ОШИБКА] Порт 8188 уже занят другим процессом.
echo ComfyUI не запускался. Закройте занявшую порт программу и повторите.
goto fail

:missing_python
echo [ОШИБКА] Не найден встроенный Python ComfyUI:
echo   %COMFY_PY%
echo Установка не изменена. Ничего не скачивалось.
goto fail

:missing_main
echo [ОШИБКА] Не найден главный файл ComfyUI:
echo   %COMFY_MAIN%
echo Установка не изменена. Ничего не скачивалось.
goto fail

:missing_powershell
echo [ОШИБКА] Не найден системный Windows PowerShell:
echo   %PS_EXE%
echo Запуск остановлен. Ничего не скачивалось.
goto fail

:run_failed
echo.
echo [ОШИБКА] ComfyUI завершился с кодом %COMFY_RC%.
echo Прочитайте сообщение выше. Повреждённые файлы не удалялись, обновления не запускались.
echo Если ошибка сохранится, передайте текст этого окна AI-ассистенту.
goto fail

:fail
echo.
echo Нажмите любую клавишу, чтобы закрыть окно...
pause >nul
exit /b 1
