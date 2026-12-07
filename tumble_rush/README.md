# Tumble Rush

A single-player obstacle-course knockout party game for Android (Flutter), in the style of party games like Stumble Guys and Fall Guys, with its own original characters, courses and name.

You are one of **24 jelly-bean racers**. The other 23 are **bots** (computer players, each with its own name, colour and skill level), so it works offline and needs no server or other players. Three knockout rounds; the last bean standing wins the **crown**.

**Install:** [Download APK](https://github.com/marukaranmaru/Startup/releases/tag/tumble-rush-latest) (open on your Android phone, tap `app-release.apk`, allow "Install unknown apps").

## How to play

- **Left thumb:** drag the joystick to run.
- **Right thumb:** **JUMP** (over gaps and the low spinning bars).
- Bumpers bounce you away, red blocks shove you, spinning bars knock you flying. Fall off the course and you respawn at the last checkpoint (white line) in races, or you're out in survival.

| Round | Name | Goal | Who goes through |
|---|---|---|---|
| 1 | **Bumper Dash** | Race to the finish: bumper field, two spinning bars, two jump gaps, sliding blocks, three narrow bridges, a giant spinner | First **12** to finish |
| 2 | **Spin Out** | Survive on a round platform with two spinning bars that speed up; jump them or get knocked off | Last **6** standing (or everyone still on after 60 s) |
| 3 | **Crown Climb** | Short, hard final course | **First** to the crown wins |

After you finish or get knocked out you can watch, or tap **Skip to results**. Your name, colour and **crowns won** are saved on the phone.

## How it works

Pure Flutter, no game engine: a `Ticker` runs the game at a fixed 120 steps a second and a `CustomPainter` draws it from above, with shadows and a bounce height for jumps.

```
lib/
  main.dart                 portrait, full screen, opens the menu
  game/level.dart           the three courses: pits, sliding blocks, spinning bars, bumpers, checkpoints
  game/world.dart           one round: movement, jumping, knockback, falling/respawn, bot AI, who qualifies
  game/match.dart           the show: 24 racers, 3 rounds, bot names and colours
  game/painter.dart         drawing: track, obstacles, beans (eyes look where they run, X eyes when stunned), crown
  screens/menu_screen.dart  name, colour, crowns, PLAY; saved with shared_preferences
  screens/game_screen.dart  game loop, joystick + JUMP, countdown, HUD (round, qualified count, position, timer), results
  widgets/controls.dart     joystick, jump button, outlined game text
test/world_test.dart        bots can finish the race; a whole show ends with one winner; floor and pits
```

**Bots:** each has a skill (speed 78-97% of yours, how reliably it jumps). In races they pick lanes, head for bridges before deep gaps, jump short gaps at the edge, steer round bumpers and try to jump spinning bars (sometimes too late). In Spin Out they wander the platform, back off the edge and jump the bars.

**Build:** `.github/workflows/tumble-rush.yml` runs on every push that touches `tumble_rush/`: `flutter create` adds the Android files, then analyze, tests, release APK, published to the `tumble-rush-latest` release. A newer push cancels an older running build. Builds are kept fast with caches (Flutter SDK, Dart packages, Gradle) and by building for 64-bit ARM phones only (`android-arm64`), which covers current Android phones.

## Ideas for later

- Online multiplayer (needs a game server, e.g. Supabase Realtime or Nakama).
- More rounds (tile-fall, team games, tail tag), random round order.
- Skins and emotes unlocked with crowns; sound effects and music; vibration on hits.
- 3D version (would need a game engine such as Unity or Godot).
