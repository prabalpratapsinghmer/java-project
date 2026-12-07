@echo off
setlocal EnableDelayedExpansion
cd /d "%~dp0"

REM Locate JDK javac compiler
where javac >nul 2>&1
if %errorlevel% equ 0 (
    set "JAVAC_CMD=javac"
) else if defined JAVA_HOME if exist "%JAVA_HOME%\bin\javac.exe" (
    set "JAVAC_CMD=%JAVA_HOME%\bin\javac.exe"
) else (
    echo [ERROR] javac not found. Please install OpenJDK 17+ or set JAVA_HOME.
    exit /b 1
)

if exist "out" rmdir /s /q "out"
mkdir "out"
if not exist "data\config" mkdir "data\config"
if not exist "data\users" mkdir "data\users"
if not exist "data\complaints" mkdir "data\complaints"
if not exist "reports" mkdir "reports"

REM Build space-safe quoted source list with forward slashes for javac @argfile
> "sources.arg" (
    for /r "src" %%F in (*.java) do (
        set "SRC_PATH=%%F"
        set "SRC_PATH=!SRC_PATH:\=/!"
        echo "!SRC_PATH!"
    )
)

echo Compiling CampusFix sources...
"%JAVAC_CMD%" -encoding UTF-8 -Xlint:all -d out @sources.arg
set "BUILD_EXIT=%errorlevel%"
del /q "sources.arg" >nul 2>&1

if %BUILD_EXIT% neq 0 (
    echo [ERROR] Compilation failed with exit code %BUILD_EXIT%.
    exit /b %BUILD_EXIT%
)

echo [OK] Build successful. Classes written to out\
exit /b 0
