@echo off
setlocal
cd /d "%~dp0"

if not exist "out\edu\nie\campusfix\Main.class" (
    echo Compiled classes not found. Running compile.bat first...
    call "%~dp0compile.bat"
    if errorlevel 1 exit /b 1
)

where java >nul 2>&1
if %errorlevel% equ 0 (
    set "JAVA_CMD=java"
) else if defined JAVA_HOME if exist "%JAVA_HOME%\bin\java.exe" (
    set "JAVA_CMD=%JAVA_HOME%\bin\java.exe"
) else (
    echo [ERROR] java runtime not found. Please install OpenJDK 17+ or set JAVA_HOME.
    exit /b 1
)

echo Launching CampusFix - Smart Campus Maintenance and Complaint Management System...
"%JAVA_CMD%" -Dsun.java2d.uiScale.enabled=true -cp out edu.nie.campusfix.Main %*
exit /b %errorlevel%
