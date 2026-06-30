@echo off
setlocal enabledelayedexpansion

cd /d "%~dp0"

echo ====================================
echo Starting SuperBizAgent
echo Project: %CD%
echo ====================================
echo.

echo [1/6] Checking Python virtual environment...
if not exist ".venv\Scripts\python.exe" (
    echo [ERROR] .venv\Scripts\python.exe was not found.
    echo Please create the virtual environment and install dependencies first:
    echo   python -m venv .venv
    echo   .venv\Scripts\python.exe -m pip install -e .
    pause
    exit /b 1
)
set "PYTHON_CMD=%CD%\.venv\Scripts\python.exe"
"%PYTHON_CMD%" --version
if errorlevel 1 (
    echo [ERROR] Failed to run virtual environment Python.
    pause
    exit /b 1
)
echo.

echo [2/6] Checking Docker...
docker info >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Docker is not running.
    echo Please start Docker Desktop, wait until it is ready, then run this script again.
    pause
    exit /b 1
)
echo [OK] Docker is running.
echo.

echo [3/6] Starting Milvus with Docker Compose...
docker compose -f vector-database.yml up -d
if errorlevel 1 (
    echo [ERROR] Failed to start Milvus.
    echo If Docker reports an .env parse error, replace lines starting with ; in .env with # comments.
    pause
    exit /b 1
)
echo [OK] Milvus compose stack started.
echo.

echo [4/6] Waiting for Milvus standalone to become healthy...
set "MILVUS_READY=0"
for /L %%i in (1,1,30) do (
    for /f "tokens=*" %%s in ('docker inspect -f "{{.State.Health.Status}}" milvus-standalone 2^>nul') do set "MILVUS_STATUS=%%s"
    if /I "!MILVUS_STATUS!"=="healthy" (
        set "MILVUS_READY=1"
        goto :milvus_ready
    )
    timeout /t 2 /nobreak >nul
)

:milvus_ready
if "%MILVUS_READY%"=="1" (
    echo [OK] Milvus standalone is healthy.
) else (
    echo [WARN] Milvus was not reported healthy yet. Continuing anyway.
)
echo.

echo [5/6] Starting MCP services...
start "SuperBizAgent CLS MCP" /min "%PYTHON_CMD%" "%CD%\mcp_servers\cls_server.py"
timeout /t 2 /nobreak >nul
start "SuperBizAgent Monitor MCP" /min "%PYTHON_CMD%" "%CD%\mcp_servers\monitor_server.py"
timeout /t 2 /nobreak >nul
echo [OK] MCP services launched.
echo.

echo [6/6] Starting FastAPI service...
start "SuperBizAgent API" "%PYTHON_CMD%" -m uvicorn app.main:app --host 0.0.0.0 --port 9900
echo Waiting for API health check...

set "API_READY=0"
for /L %%i in (1,1,30) do (
    curl.exe -fsS http://localhost:9900/health >nul 2>&1
    if not errorlevel 1 (
        set "API_READY=1"
        goto :api_ready
    )
    timeout /t 2 /nobreak >nul
)

:api_ready
echo.
if "%API_READY%"=="1" (
    echo [OK] FastAPI is running.
    echo Uploading aiops-docs markdown files...
    for %%f in ("%CD%\aiops-docs\*.md") do (
        echo   Uploading %%~nxf
        curl.exe -s -X POST http://localhost:9900/api/upload -F "file=@%%~ff" >nul 2>&1
    )
    echo [OK] Document upload step finished.
) else (
    echo [WARN] FastAPI did not pass the health check yet.
    echo Check the "SuperBizAgent API" window for logs.
)

echo.
echo ====================================
echo Startup command finished
echo Web UI:    http://localhost:9900
echo API docs:  http://localhost:9900/docs
echo Milvus UI: http://localhost:8000
echo Stop with: stop-windows.bat
echo ====================================
pause
