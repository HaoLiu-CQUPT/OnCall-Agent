@echo off
setlocal

cd /d "%~dp0"

echo ====================================
echo Stopping SuperBizAgent
echo Project: %CD%
echo ====================================
echo.

echo [1/3] Stopping Python services for this project...
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
  "$root = (Resolve-Path '.').Path.Replace('\','\\');" ^
  "Get-CimInstance Win32_Process |" ^
  "Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -and $_.CommandLine -match $root -and $_.CommandLine -match 'python|uvicorn|cls_server|monitor_server' } |" ^
  "ForEach-Object { Write-Host ('Stopping PID ' + $_.ProcessId + ': ' + $_.Name); Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
if errorlevel 1 (
    echo [WARN] Python process cleanup returned a non-zero exit code.
) else (
    echo [OK] Python service cleanup finished.
)
echo.

echo [2/3] Stopping Milvus Docker Compose stack...
docker compose -f vector-database.yml down
if errorlevel 1 (
    echo [WARN] Docker Compose down failed. Docker may not be running.
) else (
    echo [OK] Docker Compose stack stopped.
)
echo.

echo [3/3] Current Milvus containers:
docker ps --filter "name=milvus" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
echo.

echo ====================================
echo Stop command finished
echo ====================================
pause
