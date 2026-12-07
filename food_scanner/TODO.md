# Food Scanner: to revisit

Things we skipped or put off on purpose. Go through these before calling the app stable.

- [ ] **Turn Android release lint back on.** Skipped on 2026-12-07 in `.github/workflows/food-scanner.yml` (step "Skip Android release lint"), because Android lint crashed while reading the `image_picker_android` plugin's Java docs (`lintVitalAnalyzeRelease`, a bug in lint, not in our code) and failed the APK build. Lint is Android's built-in check for common mistakes in release builds (missing permissions, deprecated APIs...). To fix: try a newer Flutter / Android Gradle Plugin or `image_picker` version, remove that workflow step, and check that the APK still builds.
