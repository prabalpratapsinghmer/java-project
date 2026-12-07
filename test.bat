@echo off
setlocal
cd /d "%~dp0"

call "%~dp0compile.bat"
if %errorlevel% neq 0 exit /b %errorlevel%

where java >nul 2>&1
if %errorlevel% equ 0 (
    set "JAVA_CMD=java"
) else if defined JAVA_HOME if exist "%JAVA_HOME%\bin\java.exe" (
    set "JAVA_CMD=%JAVA_HOME%\bin\java.exe"
) else (
    echo [ERROR] java runtime not found. Please install OpenJDK 17+ or set JAVA_HOME.
    exit /b 1
)

"%JAVA_CMD%" -cp out edu.nie.campusfix.tests.TestRunner
exit /b %errorlevel%
