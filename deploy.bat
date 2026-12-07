@echo off
setlocal EnableDelayedExpansion
cd /d "%~dp0"

set "VERSION=1.0.0"
set "APP_NAME=CampusFix"
set "JAR_NAME=%APP_NAME%-%VERSION%.jar"
set "ZIP_NAME=%APP_NAME%-%VERSION%-Portable.zip"
set "DIST_DIR=dist"

REM Locate JDK tools (java, jar, jpackage)
where java >nul 2>&1
if %errorlevel% equ 0 (
    set "JAVA_CMD=java"
) else if defined JAVA_HOME if exist "%JAVA_HOME%\bin\java.exe" (
    set "JAVA_CMD=%JAVA_HOME%\bin\java.exe"
) else (
    echo [ERROR] java runtime not found. Please install OpenJDK 17+ or set JAVA_HOME.
    exit /b 1
)

where jar >nul 2>&1
if %errorlevel% equ 0 (
    set "JAR_CMD=jar"
) else if defined JAVA_HOME if exist "%JAVA_HOME%\bin\jar.exe" (
    set "JAR_CMD=%JAVA_HOME%\bin\jar.exe"
) else (
    echo [ERROR] jar tool not found. Please install OpenJDK 17+ or set JAVA_HOME.
    exit /b 1
)

set "JPACKAGE_CMD="
where jpackage >nul 2>&1
if %errorlevel% equ 0 (
    set "JPACKAGE_CMD=jpackage"
) else if defined JAVA_HOME if exist "%JAVA_HOME%\bin\jpackage.exe" (
    set "JPACKAGE_CMD=%JAVA_HOME%\bin\jpackage.exe"
)

echo ==================================================
echo One-Go Build, Test ^& Deployment: %APP_NAME% v%VERSION%
echo ==================================================

REM 1. Clean Compile
call "%~dp0compile.bat"
if %errorlevel% neq 0 exit /b %errorlevel%

REM 2. Run Full 35-Test Automated Gate
"%JAVA_CMD%" -cp out edu.nie.campusfix.tests.TestRunner
if %errorlevel% neq 0 (
    echo [ERROR] Automated test suite failed. Aborting deployment.
    exit /b 1
)

REM 3. Refresh Visual UI Verification Screenshots
"%JAVA_CMD%" -cp out edu.nie.campusfix.tests.VerificationProof
if %errorlevel% neq 0 (
    echo [ERROR] Visual verification failed. Aborting deployment.
    exit /b 1
)

REM 4. Prepare Clean dist\ Directory
if exist "%DIST_DIR%" rmdir /s /q "%DIST_DIR%"
mkdir "%DIST_DIR%\stage"
set "PORTABLE_ROOT=%DIST_DIR%\portable\%APP_NAME%-%VERSION%"
mkdir "%PORTABLE_ROOT%\data\users"
mkdir "%PORTABLE_ROOT%\data\complaints"
mkdir "%PORTABLE_ROOT%\data\config"
mkdir "%PORTABLE_ROOT%\reports"

REM 5. Build Cross-Platform Executable JAR
echo Building %DIST_DIR%\%JAR_NAME%...
"%JAR_CMD%" --create --file "%DIST_DIR%\%JAR_NAME%" --main-class edu.nie.campusfix.Main -C out .
if %errorlevel% neq 0 exit /b %errorlevel%

"%JAVA_CMD%" -jar "%DIST_DIR%\%JAR_NAME%" --headless >nul
if %errorlevel% neq 0 (
    echo [ERROR] Executable JAR headless smoke check failed.
    exit /b 1
)
echo [OK] Verified executable JAR: %DIST_DIR%\%JAR_NAME%

REM 6. Assemble Cross-Platform Portable ZIP (Windows + macOS + Linux)
copy /y "%DIST_DIR%\%JAR_NAME%" "%PORTABLE_ROOT%\%JAR_NAME%" >nul

> "%PORTABLE_ROOT%\Launch-Windows.bat" (
    echo @echo off
    echo title CampusFix - Smart Campus Maintenance System
    echo cd /d "%%~dp0"
    echo where javaw ^>nul 2^>^&1
    echo if %%errorlevel%%==0 ^(
    echo     start "" javaw -Dsun.java2d.uiScale.enabled=true -jar "%%~dp0%JAR_NAME%"
    echo ^) else ^(
    echo     java -Dsun.java2d.uiScale.enabled=true -jar "%%~dp0%JAR_NAME%"
    echo     if %%errorlevel%% neq 0 ^(
    echo         echo Java 17 or higher is required to run CampusFix.
    echo         pause
    echo     ^)
    echo ^)
)

> "%PORTABLE_ROOT%\Launch-macOS.command" (
    echo #!/usr/bin/env bash
    echo cd "$(dirname "$0")"
    echo java -Dsun.java2d.uiScale.enabled=true -jar "%JAR_NAME%"
)

> "%PORTABLE_ROOT%\Launch-Linux.sh" (
    echo #!/usr/bin/env bash
    echo set -e
    echo cd "$(dirname "$0")"
    echo exec java -Dsun.java2d.uiScale.enabled=true -jar "%JAR_NAME%" "$@"
)

> "%PORTABLE_ROOT%\QUICKSTART.txt" (
    echo CampusFix v%VERSION% - Smart Campus Maintenance ^& Complaint Management System
    echo =========================================================================
    echo.
    echo Prerequisite: Java 17 or higher ^(https://adoptium.net/^)
    echo.
    echo Windows: Double-click "Launch-Windows.bat" ^(or run: java -jar %JAR_NAME%^)
    echo macOS:   Double-click "Launch-macOS.command"
    echo Linux:   Run "./Launch-Linux.sh"
)

echo Building %DIST_DIR%\%ZIP_NAME%...
"%JAR_CMD%" -cMf "%DIST_DIR%\%ZIP_NAME%" -C "%DIST_DIR%\portable" "%APP_NAME%-%VERSION%"
if %errorlevel% neq 0 exit /b %errorlevel%
echo [OK] Built portable archive: %DIST_DIR%\%ZIP_NAME%

REM 7. Build Native Standalone Windows Application Image (bundles JRE, zero Java install required!)
if defined JPACKAGE_CMD (
    echo Building standalone native Windows application ^(%DIST_DIR%\%APP_NAME%\%APP_NAME%.exe^) via jpackage...
    copy /y "%DIST_DIR%\%JAR_NAME%" "%DIST_DIR%\stage\%JAR_NAME%" >nul
    "%JPACKAGE_CMD%" --type app-image --name "%APP_NAME%" --app-version "%VERSION%" --vendor "CSE OOP Java Team" --description "CampusFix - Smart Campus Maintenance and Complaint Management System" --input "%DIST_DIR%\stage" --main-jar "%JAR_NAME%" --main-class edu.nie.campusfix.Main --dest "%DIST_DIR%" --java-options "-Dsun.java2d.uiScale.enabled=true"
    if !errorlevel! equ 0 if exist "%DIST_DIR%\%APP_NAME%\%APP_NAME%.exe" (
        mkdir "%DIST_DIR%\%APP_NAME%\data\users" >nul 2>&1
        mkdir "%DIST_DIR%\%APP_NAME%\data\complaints" >nul 2>&1
        mkdir "%DIST_DIR%\%APP_NAME%\data\config" >nul 2>&1
        mkdir "%DIST_DIR%\%APP_NAME%\reports" >nul 2>&1
        echo [OK] Standalone native Windows executable ready: %DIST_DIR%\%APP_NAME%\%APP_NAME%.exe
    ) else (
        echo [WARN] jpackage app-image step skipped or returned non-zero. JAR and Portable ZIP are ready.
    )
) else (
    echo [INFO] jpackage not found; skipping native .exe app-image.
)

REM Clean staging directories and write SHA-256 checksums
rmdir /s /q "%DIST_DIR%\stage" >nul 2>&1
rmdir /s /q "%DIST_DIR%\portable" >nul 2>&1

> "%DIST_DIR%\SHA256SUMS.txt" (
    for %%A in ("%DIST_DIR%\*.jar" "%DIST_DIR%\*.zip") do (
        echo %%~nxA:
        certutil -hashfile "%%~fA" SHA256 | findstr /v "hash CertUtil"
    )
)

echo ==================================================
echo Deployment Complete! Artifacts in %DIST_DIR%\:
dir /b "%DIST_DIR%"
echo ==================================================
exit /b 0
