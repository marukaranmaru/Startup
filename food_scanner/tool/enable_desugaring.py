"""Turns on Java 8+ library desugaring in the generated Android app build file.
flutter_local_notifications (welcome notification) needs it. Run from food_scanner/
after `flutter create`. Safe to run twice."""
import os
import re

kts = os.path.exists('android/app/build.gradle.kts')
path = 'android/app/build.gradle.kts' if kts else 'android/app/build.gradle'
s = open(path).read()
if 'desugar_jdk_libs' not in s:
    flag = 'isCoreLibraryDesugaringEnabled = true' if kts else 'coreLibraryDesugaringEnabled true'
    s, n = re.subn(r'compileOptions\s*\{', 'compileOptions {\n        ' + flag, s, count=1)
    assert n == 1, 'compileOptions not found in ' + path
    dep = ('coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")' if kts
           else "coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'")
    s += '\ndependencies {\n    ' + dep + '\n}\n'
    open(path, 'w').write(s)
print(open(path).read())
