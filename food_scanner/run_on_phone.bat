@echo off
rem Run Food Scanner on Karan's phone (Pixel 9a) over USB, in debug mode with hot reload.
rem Double-click this file. Another phone: run_on_phone.bat <device-id>  (ids: flutter devices)
setlocal
cd /d "%~dp0"
set DEVICE=54081JEBF17643
if not "%~1"=="" set DEVICE=%~1

where flutter >nul 2>nul
if errorlevel 1 (
  echo Flutter is not on PATH. Add your flutter\bin folder to Path, then try again.
  goto :end
)

rem The repo keeps only the Android manifest; create the rest of the Android project once.
if not exist "android\app\build.gradle.kts" if not exist "android\app\build.gradle" (
  echo Creating the Android project files ...
  call flutter create --platforms=android --project-name food_scanner --org com.karanmaru .
  if errorlevel 1 goto :fail
)

rem Same Android tweaks as the GitHub build, plus the camera fix for newer Java.
powershell -NoProfile -ExecutionPolicy Bypass -File "tool\prepare_android.ps1"
if errorlevel 1 goto :fail

call flutter pub get
if errorlevel 1 goto :fail

echo.
echo Phone must be plugged in, unlocked, with USB debugging allowed.
echo Once it runs: r = hot reload, R = restart, q = quit.
echo.
call flutter run -d %DEVICE%
goto :end

:fail
echo.
echo Something failed above. Scroll up for the error.

:end
pause
