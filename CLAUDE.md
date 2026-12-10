# Notes for Claude

- Commit and push all changes to GitHub without asking for confirmation.
- With every change to an app, update that app's README (e.g. `food_scanner/README.md`) with the details needed: what changed, how it works, any setup.
- Food Scanner is in development: one APK, replaced on each build, no versioning yet.
- Keep only one build running: if a newer push starts a build, cancel the older run.
- Database changes go in `food_scanner/supabase/schema.sql` (must stay safe to re-run) and are applied to the `food-scanner` Supabase project.
- Whenever anything is changed in the live database (structure, functions, policies, or a one-off data fix), update `schema.sql` in the same turn and push it, so the repo can always recreate the database. One-off data fixes that must not re-run go in as a dated comment.
