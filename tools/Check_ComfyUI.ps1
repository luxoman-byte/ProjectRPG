<#
ProjectRPG - read-only health check for the local ComfyUI Portable NVIDIA service.

Only GET requests to the fixed local address http://127.0.0.1:8188 are made:
  /system_stats, /queue, /object_info
No workflow is submitted, no model is loaded for generation, and no file is changed.
Run: powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\Check_ComfyUI.ps1
Exit codes: 0 = service and NVIDIA CUDA device healthy; 1 = service/API unavailable;
            2 = unexpected API response or no NVIDIA CUDA device (for example CPU fallback).
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 60)]
    [int]$TimeoutSec = 5
)

$ErrorActionPreference = 'Stop'
$BaseUrl = 'http://127.0.0.1:8188'

function Format-Bytes {
    param([Parameter(Mandatory = $true)][double]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N2} GiB ({1:N0} MiB)' -f ($Bytes / 1GB), ($Bytes / 1MB)) }
    if ($Bytes -ge 1MB) { return ('{0:N1} MiB' -f ($Bytes / 1MB)) }
    return ('{0:N0} байт' -f $Bytes)
}

function Get-LocalJson {
    param([Parameter(Mandatory = $true)][string]$Path)
    # Literal loopback URL only; never derived from user input or a remote service.
    return Invoke-RestMethod -Uri ($BaseUrl + $Path) -Method Get -TimeoutSec $TimeoutSec -ErrorAction Stop
}

Write-Host '=== ProjectRPG: проверка локального ComfyUI ==='
Write-Host ('Адрес: ' + $BaseUrl)

try {
    $stats = Get-LocalJson -Path '/system_stats'
} catch {
    Write-Host ('[ОШИБКА] Сервис недоступен: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host 'Запустите tools\Start_ComfyUI.bat и дождитесь сообщения "To see the GUI go to".'
    Write-Host 'Проверка не изменяла настройки, файлы или процессы.'
    exit 1
}

if ($null -eq $stats.system -or $null -eq $stats.devices) {
    Write-Host '[ОШИБКА] Ответ /system_stats не похож на ComfyUI (нет system или devices).' -ForegroundColor Red
    exit 2
}

$sys = $stats.system
$devices = @($stats.devices)
$gpu = @($devices | Where-Object { $_.type -eq 'cuda' -and $_.name -match 'NVIDIA' })
if ($gpu.Count -eq 0) {
    Write-Host '[ОШИБКА] NVIDIA CUDA-устройство не найдено.' -ForegroundColor Red
    Write-Host ('Устройства, о которых сообщает сервис: ' + (($devices | ForEach-Object { $_.type }) -join ', '))
    Write-Host 'Это не подтверждает NVIDIA-генерацию; возможно, используется CPU fallback.'
    exit 2
}

try {
    $queue = Get-LocalJson -Path '/queue'
    $objects = Get-LocalJson -Path '/object_info'
} catch {
    Write-Host ('[ОШИБКА] Сервис отвечает не на все обязательные локальные API: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}

# /queue is expected to be {"queue_running": [...], "queue_pending": [...]}.
if ($null -eq $queue.PSObject.Properties['queue_running'] -or $null -eq $queue.PSObject.Properties['queue_pending']) {
    Write-Host '[ОШИБКА] Ответ /queue не содержит queue_running и queue_pending.' -ForegroundColor Red
    exit 2
}
$running = @($queue.queue_running).Count
$pending = @($queue.queue_pending).Count
$nodeCount = @($objects.PSObject.Properties).Count
if ($nodeCount -lt 2) {
    Write-Host '[ОШИБКА] /object_info вернул подозрительно пустой каталог узлов.' -ForegroundColor Red
    exit 2
}

$cudaRuntime = 'не указана отдельно в /system_stats'
if ($sys.pytorch_version -match '\+cu(\d+)') {
    $digits = $Matches[1]
    if ($digits.Length -ge 3) { $cudaRuntime = ($digits.Substring(0, $digits.Length - 1) + '.' + $digits.Substring($digits.Length - 1)) }
    else { $cudaRuntime = $digits }
    $cudaRuntime = $cudaRuntime + ' (из суффикса PyTorch; полный CUDA runtime проверяется встроенным Python)'
}

Write-Host '[OK] Локальный сервис ComfyUI доступен.'
Write-Host ('  ComfyUI:            ' + $sys.comfyui_version)
Write-Host ('  Python:             ' + (($sys.python_version -split ' ')[0]))
Write-Host ('  PyTorch:            ' + $sys.pytorch_version)
Write-Host ('  CUDA runtime сборки: ' + $cudaRuntime)
Write-Host ('  Frontend:           ' + $sys.required_frontend_version)
Write-Host ('  Режим развёртывания: ' + $sys.deploy_environment)
Write-Host ''
Write-Host ('[OK] GPU: ' + $gpu[0].name)
Write-Host ('  Тип:                ' + $gpu[0].type)
Write-Host ('  VRAM всего:         ' + (Format-Bytes -Bytes ([double]$gpu[0].vram_total)))
Write-Host ('  VRAM свободно:      ' + (Format-Bytes -Bytes ([double]$gpu[0].vram_free)))
Write-Host ('  RAM всего:          ' + (Format-Bytes -Bytes ([double]$sys.ram_total)))
Write-Host ('  RAM свободно:       ' + (Format-Bytes -Bytes ([double]$sys.ram_free)))
Write-Host ''
Write-Host '[OK] Локальные API:'
Write-Host '  GET /system_stats:  HTTP 200'
Write-Host '  GET /object_info:   HTTP 200'
Write-Host ('  Узлов в каталоге:   ' + $nodeCount)
Write-Host '  GET /queue:         HTTP 200'
Write-Host ('  В очереди/выполняется: ' + $running)
Write-Host ('  Ожидает:            ' + $pending)
Write-Host ''
Write-Host 'ПРОВЕРКА ЗАВЕРШЕНА: сервис доступен, NVIDIA CUDA видна.'
Write-Host 'Это проверка инфраструктуры, НЕ тест генерации: workflow не отправлялся, наличие модели здесь не проверяется.'
exit 0
