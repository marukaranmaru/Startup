# Notes for Claude

- Never push (to main or any branch) without asking Karan first and getting a yes.
- With every change to an app, update that app's README (e.g. `food_scanner/README.md`) with the details needed: what changed, how it works, any setup.
- Food Scanner is in development: one APK, replaced on each build, no versioning yet.
- Keep only one build running: if a newer push starts a build, cancel the older run.
- Database changes go in `food_scanner/supabase/schema.sql` (must stay safe to re-run) and are applied to the `food-scanner` Supabase project.
