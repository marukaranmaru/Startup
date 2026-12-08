# Prepares the generated android/ folder for a local build on Windows (used by run_on_phone.bat).
# Run from anywhere; it works in food_scanner/. Safe to run more than once.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)

# 1. Java 8+ library desugaring for flutter_local_notifications.
#    Same as tool/enable_desugaring.py, which the GitHub build uses.
$app = if (Test-Path 'android/app/build.gradle.kts') { 'android/app/build.gradle.kts' } else { 'android/app/build.gradle' }
$kts = $app.EndsWith('.kts')
$s = Get-Content $app -Raw
if ($s -notmatch 'desugar_jdk_libs') {
    $flag = if ($kts) { 'isCoreLibraryDesugaringEnabled = true' } else { 'coreLibraryDesugaringEnabled true' }
    $re = [regex]'compileOptions\s*\{'
    if (-not $re.IsMatch($s)) { throw "compileOptions not found in $app" }
    $s = $re.Replace($s, "compileOptions {`n        $flag", 1)
    $dep = if ($kts) { 'coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")' } else { "coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'" }
    $s += "`ndependencies {`n    $dep`n}`n"
    [IO.File]::WriteAllText((Resolve-Path $app), $s)
    Write-Host "Turned on desugaring in $app"
}

# 2. Camera plugin fix for newer Java (the one Android Studio ships).
#    camera_android_camerax fails with "CallbackToFutureAdapter not found" because
#    androidx.concurrent:concurrent-futures is missing from its compile classpath; add it.
$root = if (Test-Path 'android/build.gradle.kts') { 'android/build.gradle.kts' } else { 'android/build.gradle' }
$r = Get-Content $root -Raw
if ($r -notmatch 'concurrent-futures') {
    $r += @'

// Added by tool/prepare_android.ps1: camera_android_camerax needs concurrent-futures to compile on newer Java.
subprojects {
    if (project.name == "camera_android_camerax") {
        project.plugins.withId("com.android.library") {
            project.dependencies.add("implementation", "androidx.concurrent:concurrent-futures:1.2.0")
        }
    }
}
'@
    [IO.File]::WriteAllText((Resolve-Path $root), $r)
    Write-Host "Added the camera fix to $root"
}
