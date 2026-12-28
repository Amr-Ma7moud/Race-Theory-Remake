# Race Theory gameplay roadmap

Start with a single question. Can you choose any of the 72 cars, drive a lap of Alpine with the keyboard, drift a bend, recover from a mistake and get back to the menu?

Work through one phase at a time. Check off tasks as you verify them. At each **review**, record the changed files, commands, results, a short playable demonstration and any unresolved defects. Pause for review before starting the next phase. All new file names, bindings, thresholds and game rules below are proposals. Existing files are linked. Evidence through phase 4 is recorded below. Manual handling, camera and time-trial review remain open.

| Phase | Playable result | Depends on |
|---|---|---|
| [1](#1-driving) | All 72 cars drive on Alpine | Baseline below |
| [2](#2-camera-and-hud) | Readable speed, minimap and responsive chase camera on four circuits | 1 |
| [3](#3-sound-and-effects) | You can hear a shift and see a slide | 1–2 |
| [4](#4-time-trial) | Complete a valid timed lap and beat it | 1–2 |
| [5](#5-ai-opponents) | Race against a field of cars | 1, 2, 4 |
| [6](#6-race-flow) | Finish, retry or leave a complete offline race | 3–5 |
| [7](#7-saves-and-settings) | Keep records and preferences across launches | 4, 6 |
| [8](#8-performance-and-release) | Verify an exported offline build on target hardware | 1–7 |
| [9](#9-optional-progression) | Complete a championship and customize a car | 7–8 |
| [10](#10-optional-multiplayer) | Finish a private online race | 6–8, independent of 9 |

## Starting point and responsibilities

The [race scene](../scenes/race.tscn) loads a car at the first grid slot. [race.gd](../scripts/race.gd) updates the chase camera and live HUD after each driving tick. The [pause menu](../scripts/ui/sub-menu.gd) has handlers for pause, resume, quit confirmation and return to menu. Restart and Settings are disabled until phases 4 and 7. Confirm these paths during the baseline.

**Agreed direction** — Smooth keyboard controls, quick arcade steering, easy drifting and all 72 cars on Alpine come first. Preserve the showroom and live menu preview. Fifteen grid slots describe physical capacity. Measured races determine the supported field size.

| Owner | Responsibility | Introduce in phase |
|---|---|---|
| Race scene | Load the selected track, spawn cars and release resources | 1 |
| Driver | Supply controls from one source per car, keyboard or AI | 1, then 5 |
| Vehicle controller | Simulate motion and publish telemetry, shifts, impacts and recovery | 1 |
| Camera, HUD and feedback | Present vehicle and race state | 2–3 |
| Circuit route and lap tracker | Share world geometry and track progress separately for each racer | 4 |
| Race director | Coordinate start, pause, finish and retry across racers | 4–6 |
| Profile store | Preserve records and preferences across launches | 7 |

Record automated checks, hand-driven laps and hardware benchmarks separately. Leave unverified requirements open with the reason. Report exact created, modified and deleted paths at review. No commits or pushes without authorization.

## 0. Baseline before driving

- [x] Record the current Git status, including untracked scenes and scripts. Keep the existing local work intact. Use Godot 4.7.2 and let it finish importing assets.
- [x] Exercise the configured F5 startup scene through splash, menu, Garage, Tracks and Drive. Select **Highland Pass** for Alpine. Its key is `main_world` and its scene is [main_world.tscn](../scenes/world/main_world.tscn). F6 on [race.tscn](../scenes/race.tscn) defaults to Fern Run and Supra #069 when the session is empty.
- [x] Repair [main_screen_hud.gd](../tests/main_screen_hud.gd). Keep scene switching disabled for this test. Check Drive, Garage, Tracks, Showroom, Settings and Quit by purpose, replace the obsolete `_roll_out_btn` reference with Drive, and verify the selected ID and circuit reach the session. Keep the live 3D preview regression check.
- [x] Repair [speed_hud.gd](../tests/speed_hud.gd). Launch through Drive with [LoadingScreen](../scripts/ui/loading_screen.gd) active, bound the wait for the race scene, expect a player marker at spawn, and find the finish beneath the loaded track under `scene`. Keep independent tests for formatting, notices and HUD modes.
- [x] Add a pause smoke test. Escape opens the menu once. Resume restores control. Escape inside confirmation cancels only the dialog. Denying quit stays paused. Confirming quit returns to an unpaused menu. Check focus and the Close button. Disable unfinished actions until connected.
- [x] Capture a baseline frame time on Alpine with one stationary car. Save the hardware, graphics settings and camera view for later comparisons.

Run these from the repository root. These are existing checks. Test names introduced in the phases below are proposed additions.

```sh
godot --headless --script tests/main_screen_hud.gd
godot --headless --script tests/speed_hud.gd
godot --headless --script tests/vehicle_stats.gd
godot --headless --script tests/vehicle_rigs.gd
godot --headless --script tests/world_collision.gd
godot --headless --script tests/racing_infrastructure.gd
godot --headless --script tests/phase0.gd
godot --windowed --resolution 1920x1080 --disable-vsync --audio-driver Dummy --script tests/phase0.gd
```

Check each log for script errors and its success message. A failed assertion can leave Godot running. Keep headless checks separate from rendered driving and listening tests.

**Baseline review** — Save results for all six commands and the pause smoke test. Resolve stale HUD expectations before judging gameplay regressions. Record unrelated failures separately. Investigate timeouts and missing success markers.

### Phase 0 results · 2026-12-26

**Awaiting review.** Godot 4.7.2 stable, master at `b3f4524` plus local work. The initial `git status --short --branch -uall` listed 186 modified and 231 untracked files. Run the checks against this working tree. The commit alone lacks the race and menu scenes.

| Check | Observed result |
|---|---|
| Main screen | Passed all six actions, live car and track changes, focus and session selection. At design size the buttons measured 452 × 50–51 pixels. |
| Speed HUD | Passed Drive through loading, grid marker, four maps, formatting, notices and HUD modes. |
| Vehicle profiles and rigs | 72 profiles and 72 rigs passed. |
| Collision | 8,704 stations across four circuits, zero reported failures. |
| Racing infrastructure | 15 slots per circuit, 66 boards and 1,629 fans, zero cumulative failures. |
| [Startup and pause](../tests/phase0.gd) | Passed headless and rendered. The script uses the configured startup scene, button signals and Escape input. It checks #069 at Alpine Slot01, resume, confirmation focus, Escape, deny, Close and return to an unpaused menu. Direct race launch separately loaded #069 on Fern Run. |

**Stationary baseline** — Ryzen 5 3500U, Radeon Vega 8 (RADV RAVEN), Vulkan Forward+, windowed 1920 × 1080, scale 1.0, VSync off, dummy audio. Alpine at dusk, Supra #069, Slot01, active chase camera at local (0, 2.2, 6). After 30 warm-up frames, 120 frame intervals averaged **81.14 ms (12.32 FPS)** with 101.96 ms p95 and 127.57 ms maximum. The earlier 10.55 FPS run overlapped another test and is excluded. Repeat this isolated measurement after adding physics. This is a single stationary sample without AI or driving.

**Open issue** — Both startup runs exited successfully but Godot warned about two leaked ObjectDB instances. Verbose headless output identified two unnamed `RefCounted` objects. Explicit scene cleanup did not remove the warning. Investigate repeated scene changes before treating cleanup as verified. The automated flow does not establish manual mouse usability or driving performance.

## 1. Driving

**Build in three passes.** Get #069 moving first. Tune #058 (FWD), #069 (RWD) and #071 (AWD) next. The current definitions cover 3 FWD, 55 RWD and 14 AWD cars. Then run the whole catalog. Keep the current camera attached for this phase.

### 1A. Spawn and move

- [x] Keep [race.gd](../scripts/race.gd) responsible for loading the chosen circuit and vehicle. Turn the race-only `car` anchor into a `CharacterBody3D` with [the race controller](../scripts/driving/car_controller.gd). Keep the shared showroom model free of driving physics.
- [x] Use [VehicleLoader](../scripts/vehicles/vehicle_loader.gd) once per car. Attach the visual and add a collision shape directly to the physics body using [create_body_hull()](../scripts/vehicles/vehicle.gd). Use the box proxy if necessary and log the affected ID. Verify the first grid slot faces local −Z and the wheels sit on the deck.
- [x] Add Input Map actions for W/up throttle, S/down brake then reverse after stopping, A/D or arrows steer, Space handbrake and R recovery. Keep H for HUD modes and Escape for pause. A/D, arrows and Space overlap UI actions in [project.godot](../project.godot). Gate driving input while paused or unfocused. Clear latched controls on focus loss and reset. Test that Space used to resume cannot engage the handbrake. Require a fresh brake press at rest to reverse.
- [x] Separate control input from movement. Pass steering, throttle, brake and handbrake values into each physics tick so AI and tests can use the same vehicle. Smooth keyboard input, return steering to center quickly and reduce steering lock at speed.
- [x] Implement forward acceleration, coasting, braking, reverse and wall sliding. Use metres and seconds internally. Apply gravity while airborne and limit steering authority without ground contact. Check a straight launch, full stop and reverse before adding drifting.

**Checkpoint 1A** — Launch #069 through Drive, accelerate, steer both ways, stop, reverse, pause and quit on Alpine. Verify reloading starts at rest.

### 1B. Handling and individual cars

- [x] Read [VehicleStats](../scripts/vehicles/vehicle_stats.gd). Start from 0–100 time, stopping distance, top speed, handling, drivetrain and gear count. Use power, torque and mass to shape acceleration where needed. Avoid counting the same performance advantage twice.
- [x] Create a test-only level strip with a repeatable launch point and sufficient braking distance. From rest with full throttle, then from 100 km/h with full braking, compare measured acceleration and braking with the fictional targets. A starting tolerance is ±10% for 0–100 and 100–0. Record outliers by catalog ID. Keep top speed tests on a long enough straight.
- [x] Sample the road near each wheel, ignore the car itself and smooth the surface normal. Follow banking, slopes and crests without snapping to walls or a lower road. Use bounded visual suspension travel.
- [x] Separate forward and sideways speed. Reduce rear grip on handbrake, allow countersteer and restore grip progressively. Tune for quick turn-in and easy recovery. Check that releasing the handbrake does not fling the car sideways.
- [x] Add automatic gears, idle RPM, redline and distinct upshift/downshift thresholds. Define missing engine values as tunable defaults. Expose speed, gear, RPM, inputs, wheel contact, slip and impact events to later phases.
- [x] Feed signed distance traveled **per tick**, front steering angle and compression to [wheel.pose()](../scripts/vehicles/components/wheel_assembly.gd). Call `pose_steering()` where supported. Reset wheel spin after teleporting.

**Checkpoint 1B** — Log the three reference cars’ acceleration, stopping distance and drift recovery. Replay the same tick-indexed inputs at two render rates with a fixed physics tick. Investigate differences before expanding coverage. Report balance deviations separately from broken controls.

### 1C. Recovery and validation

- [x] Use the assigned grid slot until phase 4 provides validated route progress. R restores the car to the slot, clears velocity and input, and resets the camera. Add automatic recovery below the world. Emit a recovery event for timing rules.
- [x] Add `tests/driving.gd`. Cycle all 72 cars individually on Alpine. Verify correct ID, usable shape, stable spawn, movement in the right direction, steering, braking, reverse, reset and cleanup. Compare tested IDs with the catalog and reject duplicates or omissions. Print failed IDs and totals. Run timed acceleration and braking checks separately on the level strip.
- [ ] Manually drive the bridge, tunnel, switchbacks and start-line seam. Try a glancing wall hit, a head-on stop and a high-speed collision with #069. Check for tunneling, wheel clipping and permanent loss of control.
- [x] Re-run showroom navigation and motion tests to catch shared-model regressions.

**Review** — Require 72/72 automated driving checks plus a manually completed Alpine lap with each drivetrain. Demonstrate one controlled drift and recovery. Record which cars were hand-driven separately from automated coverage.

### Phase 1 evidence · 2026-12-26

**Manual review pending.** Choose Highland Pass in Tracks. W or ↑ accelerates, A/D or ←/→ steer, Space slides, and R returns to the grid. Hold S or ↓ to stop, release it and press again to reverse. Release held controls after pause or reset. H cycles the existing HUD modes. Phase 2 connects live HUD values.

The race controller uses the rated sprint and braking targets, power-to-mass taper above 100 km/h and drivetrain-dependent grip during slides. RPM and gearing are arcade estimates. Torque is already represented indirectly by the sprint target. Suspension uses four ground rays and bounded wheel offsets. Automatic recovery triggers 250 m below the grid. Phase 1 used the fixed camera. Phase 2 replaces it with the chase rig.

| Car | 0–100 km/h | 100–0 km/h | Top speed | Scripted Alpine lap |
|---|---:|---:|---:|---:|
| #058 Golf FWD | 7.65 s | 40.77 m | 202 km/h | 17,170 ticks |
| #069 Supra RWD | 1.55 s | 17.77 m | 500 km/h | 16,937 ticks |
| #071 Skyline AWD | 3.05 s | 30.77 m | 338 km/h | 16,995 ticks |

- All 72 cars passed the grid and strip checks within the proposed 10% sprint and braking tolerance. The Supra stopped head-on and slid on a glancing hit against a 15 cm test wall at an initial 500 km/h. This fixture does not certify every Alpine barrier.
- The three reference cars followed consecutive Alpine road stations at approximately 60 km/h through the finish, with no ticks below two wheel contacts. These are automated traversals, not player lap times. On the strip, lateral speed fell from 8.24–9.42 m/s to below 0.001 m/s after releasing the slide. Exit speed was about 67 km/h.
- The Supra keyboard replay reached the same position, speed (59.20 km/h) and heading at both simulated frame rates. The startup and pause test still reports the phase 0 exit warning.
- Showroom motion passed 72/72. The navigation test fails at [line 40](../tests/showroom_navigation.gd#L40). The existing showroom layout gives the P, W and Escape buttons zero size. No showroom files were changed.
- **Review still needed** — Hand-drive the three cars, check wheel contact and clipping on the bridge, tunnel, bends and seam, and test barrier recovery. Check steering feel on real hardware. No manual laps are claimed.

```sh
godot --headless --script tests/driving.gd
ALPINE_LAPS=1 godot --headless --script tests/driving.gd -- 58 69 71
godot --headless --fixed-fps 30 --script tests/driving_input.gd
godot --headless --fixed-fps 120 --script tests/driving_input.gd
godot --headless --script tests/phase0.gd
godot --headless --script tests/speed_hud.gd
godot --headless --script tests/main_screen_hud.gd
godot --headless --script tests/showroom_motion.gd
timeout 60 godot --headless --script tests/showroom_navigation.gd
```

## 2. Camera and HUD

- [x] Add `scripts/driving/chase_camera.gd` to the existing camera rig. Smooth position and heading separately. Follow the direction of travel gently during slides, keep the horizon readable on banks and snap to the new pose after reset.
- [x] Add collision avoidance between the car and camera, excluding the player's own collider. Test tunnel entrances, walls and crests. Tune distance for short and long cars. Add modest speed-based field of view and a rear-view action.
- [x] In [race.gd](../scripts/race.gd), bind the track once. Feed [SpeedHUD](../scripts/ui/speed_hud.gd) through `set_vehicle()` and `set_positions()` continuously. Keep timing and standings empty until their systems supply real values.
- [x] Preserve Full, Minimal and Cinematic modes. Check reverse gear, throttle and brake bars, redline and heading. Confirm the marker follows the correct road through the start-line seam.
- [x] Extend the HUD test to compare displayed values against a moving car, including reset. Run a short drive on Alpine, Saltwind, Red Gorge and Fern Run. Inspect 1280×720 and 1920×1080 renders.

**Review** — Complete a lap on each circuit with the chase camera. No sustained wall obstruction, severe jitter or marker jumps. Speed agrees with controller telemetry after rounding. H switches all three modes.

### Phase 2 results · 2026-12-26

**Ready for review.** Hold C to look behind and release to return. H cycles Full, Minimal and Cinematic. R resets the vehicle and camera together. The [camera](../scripts/driving/chase_camera.gd) sizes the boom from the model, sweeps a 22 cm radius sphere against obstacles and increases vertical field of view from 60° to 69° with speed. The gauge and minimap read the controller after movement. The lap timer and standings stay hidden until data is available.

| Automated Supra lap | Physics ticks | Largest camera step | Blocked sight lines |
|---|---:|---:|---:|
| Fern Run | 12,879 | 0.2833 m | 0 |
| Alpine | 16,937 | 0.2832 m | 0 |
| Saltwind | 14,620 | 0.2832 m | 0 |
| Red Gorge | 18,092 | 0.2831 m | 0 |

The [lap fixture](../tests/chase_camera.gd) steers around each deck at about 60 km/h, sampling at 60 physics ticks per simulated second. It checks the camera-to-car ray, camera displacement, player marker continuity and rounded speed. The [HUD test](../tests/speed_hud.gd) covers gear, reverse, RPM, redline, controls, heading, rear view, reset, wall clearance and HUD modes. The keyboard replay passed at a simulated 30 FPS.

Inspected 16 Vulkan Forward+ captures across four circuits. Alpine and Fern Run used #069 at 1920 × 1080. Saltwind used #058 and Red Gorge used #189 at 1280 × 720. Each set includes Full, Minimal, Cinematic and rear view. These are sampled views. Manual high-speed driving, slide feel and sustained frame rate remain unverified.

```sh
godot --headless --script tests/speed_hud.gd
godot --headless --script tests/chase_camera.gd
godot --headless --fixed-fps 30 --script tests/driving_input.gd
```

## 3. Sound and effects

- [x] Inventory [existing effects](effects/README.md). Tire roll and wind already loop. The engine rev is a single five-second clip. Prepare seamless idle, low and high RPM loops plus shift and impact sounds. Record asset sources.
- [x] Add `scripts/driving/vehicle_feedback.gd`. Crossfade engine layers by RPM and load. Drive rolling and wind volume from speed. Trigger one shift sound per gear change and scale impacts by collision severity.
- [x] Trigger tire squeal and smoke only during sustained grounded slip. Use separate start and stop thresholds. Emit dust only on identified loose surfaces and sparks on suitable hard impacts. Cap skid mark length and reuse emitters.
- [x] Reuse [set_running_lights()](../scripts/vehicles/components/panel_motion.gd) for supported lamps. Add independent brake intensity without changing other instances of the same model. Keep showcase animation separate. Check cars with missing light profiles and avoid illuminating unrelated bodywork.
- [x] Add engine, effects and ambience audio buses. Stop sounds and clear trails on reset and scene exit. Route restart through the same cleanup when added in phase 4. Reduce distant opponent effects when AI arrives.
- [x] Run `tests/effects.gd` and add `tests/vehicle_feedback.gd` for event counts, cooldowns and cleanup. Listen through idle, acceleration, shifts, braking and drifting.

**Review** — Record a launch, drift, wall contact and reset. Verify no repeated impact spam, floating smoke, trails across teleports or lingering race audio in the menu.

### Phase 3 results · 2026-12-26

**Ready for review.** Recorded and listened to a scripted Alpine run with #069, including idle, launch, a shift into second, a handbrake slide, a guardrail impact, braking and recovery. The run produced three gear cues including engagement and downshift, one impact cue despite continued rail contact, and 110 skid segments before recovery. The first sample after recovery had zero marks. The video uses fixed stepping at 30 FPS and does not measure real-time performance.

[Sound sources, mixing and surface rules](effects/README.md#phase-3-race-feedback) document the shared audio set. Dust currently covers only verified Alpine scree. Brake lights require dedicated profile materials. Restart and opponent distance mixing await phases 4 and 5.

All six commands passed. The feedback test verifies cue counts, slip hysteresis, airborne suppression, dust classification, light isolation, bounded skid storage and release of the audio player. Showroom motion covered 72 cars. The startup test still emitted the phase 0 warning about two ObjectDB instances at exit. The existing showroom navigation issue remains outside this phase.

```sh
godot --headless --script tests/effects.gd
godot --headless --script tests/vehicle_feedback.gd
godot --headless --script tests/driving_input.gd
godot --headless --script tests/speed_hud.gd
godot --headless --script tests/phase0.gd
godot --headless --script tests/showroom_motion.gd
```

**Files added**

- `default_bus_layout.tres`
- `scripts/driving/vehicle_feedback.gd`, `scripts/driving/vehicle_feedback.gd.uid`
- `scripts/driving/tire_effects.gd`, `scripts/driving/tire_effects.gd.uid`
- `tests/vehicle_feedback.gd`, `tests/vehicle_feedback.gd.uid`
- `assets/effects/audio/Idle.ogg`, `assets/effects/audio/Idle.ogg.import`
- `assets/effects/audio/Low.ogg`, `assets/effects/audio/Low.ogg.import`
- `assets/effects/audio/High.ogg`, `assets/effects/audio/High.ogg.import`
- `assets/effects/audio/Shift.ogg`, `assets/effects/audio/Shift.ogg.import`
- `assets/effects/audio/Impact.ogg`, `assets/effects/audio/Impact.ogg.import`

**Files updated**

- `scripts/race.gd`, `scripts/driving/car_controller.gd`, `scripts/vehicles/components/panel_motion.gd`
- `tests/driving_input.gd`, `tests/effects.gd`
- `documentation/effects/README.md`, `documentation/GAMEPLAY_ROADMAP.md`

No project files deleted.

## 4. Time trial

### 4A. Make solo modes reachable

- [x] Extend [GameSession](../scripts/ui/game_session.gd) with a mode alongside the vehicle ID and circuit key. Offer Free Drive and Time Trial through Drive. Keep F6 usable with Free Drive defaults. Update the menu and launch tests together.
- [x] Introduce `scripts/racing/race_director.gd` for solo play. Coordinate ready, driving, pause and restart. Connect the existing Restart action to reset the car, camera, effects, inputs, clock and tracker together. Keep recovery distinct from restarting an attempt.
- [x] Verify Free Drive has no lap requirements or record writes. Show a waiting-for-start state in Time Trial.

### 4B. Route and timing

- [x] Extract shared route data from the existing HUD map logic. Use `Circuit/Deck/Collision` and `Racing/StartFinish` in each world. Store ordered points, forward directions, cumulative distance and road width. Use full-resolution 3D points before the HUD projects and simplifies them. The current deck stores 24 face vertices per station with the center at offset 1. Validate this layout, transform into world space and index distance zero at the finish. Test closure and direction against the grid on all four circuits. If the route is invalid, keep Free Drive available and explain why timing is disabled.
- [x] Upgrade recovery to a clear, grounded pose aligned with the route behind the next required gate. Reject jumps to later segments. Clear the previous motion segment on teleport so recovery cannot count as crossing a gate.
- [x] Add `scripts/racing/lap_tracker.gd` per racer. Place ordered gates across the usable road, including before and after shortcut-prone bends. Test the segment between consecutive positions against each gate so fast cars cannot skip a thin trigger.
- [x] Start the clock on the first forward finish-line crossing from the grid. Interpolate crossing time within the physics tick. Verify a synthetic crossing with known timing to within one tick. Count a completed lap only after all gates and another forward finish crossing. Suppress duplicate crossings while stationary or oscillating on the line.
- [x] Skipping a gate or crossing the finish in reverse invalidates the attempt. Each recovery during a valid timed lap adds three seconds to the current sector and lap. Explain the reason immediately. Restart timing at the next valid start crossing. Detect sustained reverse travel along the route and clear the warning once corrected.
- [x] Use elapsed physics time, excluding pauses. Add sector splits and compare with the best valid lap for the same circuit and car. Keep records in memory until phase 7. Replace sample menu times with an empty state when no record exists.
- [x] Connect `set_lap()` and `notify_racer()`. Refresh both the circuit card and track drawer. Test that switching cars cannot show another car’s time.
- [x] Add `tests/lap_tracker.gd` for first crossing, two consecutive laps, reverse crossing, missed gate, reset, high-speed crossing and pause. Exercise every route.

**Review** — Drive a valid lap on each circuit. Verify that a shortcut or reverse crossing disqualifies the lap and that recovery keeps the lap eligible with the penalty included. Beat a valid lap and verify the recorded improvement.

### Phase 4 results · 2026-12-27

**Manual review pending.** Pressing **Drive** opens the mode drawer with **Free Drive** and **Time Trial**. F6 on [race.tscn](../scenes/race.tscn) still defaults to Free Drive (#069 on Fern Run). Pause **Restart** is now enabled (only **Settings** stays disabled until phase 7) and resets the car to `Slot01`, camera, effects, inputs, clock and tracker while preserving personal bests. Recovery (**R** or falling 250 m below the grid) stays distinct from Restart: in Free Drive it returns to `Slot01`, and during a timed lap it returns the car to the road near its recent position behind the next required gate. The HUD shows the three-second penalty. Recovery cannot clear an invalid lap or count as crossing a checkpoint.

[circuit_route.gd](../scripts/racing/circuit_route.gd) extracts full-resolution 3D station data from `Circuit/Deck/Collision` (24 vertices/station, offset 1 center, offset 2 next center, 0/7 asphalt edges, 13/19 shoulder edges), indexes distance zero at `Racing/StartFinish`, validates closure and direction against `StartFinish` and `Racing/Grid/Slot01`, and feeds [SpeedHUD](../scripts/ui/speed_hud.gd). Invalid routes fall back to Free Drive and display the reason.

[lap_tracker.gd](../scripts/racing/lap_tracker.gd) places ordered gates (base ~200 m spacing, exact 1/3 and 2/3 sector gates, and entry/exit gates around bends ≥35° over 22 m) and tests 3D motion segments against gate ribbons with sub-tick linear interpolation and finish-line hysteresis. Personal bests (total time + 3 sector splits) live in memory in [GameSession](../scripts/ui/game_session.gd) keyed by `circuit_key:vehicle_id`. Hardcoded sample menu lap times were replaced with `--:--.--`.

| Automated real-physics Time Trial lap (#069, ~65 km/h) | Gates | Recorded time / PB | Sector sum | Ticks | Invalidations |
|---|---:|---:|---:|---:|---|
| Fern Run | 22 | 196.52 s | 196.52 s | 11,893 | none |
| Alpine (`main_world`) | 30 | 258.92 s | 258.92 s | 15,637 | none |
| Saltwind | 22 | 223.23 s | 223.23 s | 13,496 | none |
| Red Gorge | 37 | 276.74 s | 276.74 s | 16,707 | none |

All automated checks passed (`tests/lap_tracker.gd`, `tests/main_screen_hud.gd`, `tests/phase0.gd`, `tests/speed_hud.gd`, `tests/driving_input.gd` at 30 and 120 FPS, `tests/vehicle_feedback.gd`, and `tests/chase_camera.gd` across all four circuits with 0 blocked sight lines). Verbose check on `tests/lap_tracker.gd` confirmed the 4 exit ObjectDB warnings belong to `Idle.ogg` audio playback shutting down immediately on exit, not Phase 4 scripts.

**Review still needed** — Hand-drive valid laps on each circuit, verify live HUD notices/readability (READY, INVALID, sectors, WRONG WAY, NEW BEST) in a rendered window, and test beating a valid lap manually.

```sh
godot --headless --script tests/lap_tracker.gd
godot --headless --script tests/main_screen_hud.gd
godot --headless --script tests/phase0.gd
godot --headless --script tests/speed_hud.gd
godot --headless --fixed-fps 30 --script tests/driving_input.gd
godot --headless --fixed-fps 120 --script tests/driving_input.gd
godot --headless --script tests/vehicle_feedback.gd
godot --headless --script tests/chase_camera.gd
```

**Files added**

- `scripts/racing/circuit_route.gd`, `scripts/racing/lap_tracker.gd`, `scripts/racing/race_director.gd`
- `tests/lap_tracker.gd`

**Files updated**

- `scripts/ui/game_session.gd`, `scripts/ui/main_screen_hud.gd`, `scripts/ui/touge_circuit_card.gd`, `scripts/ui/speed_hud.gd`, `scripts/ui/sub-menu.gd`
- `scripts/driving/car_controller.gd`, `scripts/race.gd`
- `tests/main_screen_hud.gd`, `tests/phase0.gd`, `tests/speed_hud.gd`, `tests/driving_input.gd`
- `documentation/GAMEPLAY_ROADMAP.md`

No project files deleted.

## 5. AI opponents

- [ ] Extend the phase 4 director with a test race using a fixed lap count, opponent list, common release tick, one tracker per car and a finish order. Support repeatable runs before the public Quick Race menu exists.
- [ ] Give rivals the same controller without player input, HUD or camera. Define car-to-car response before testing overtakes. Exercise side contact, rear impact, stationary obstruction and grid starts. Confirm that cars cannot push one another through barriers.

- [ ] Add `scripts/racing/ai_driver.gd` using the phase 1 input interface. Start with one opponent on Alpine, no overtaking and no player interference. Log its route position, desired speed and actual speed.
- [ ] Follow a point ahead on the route. Increase lookahead with speed. Limit route searches to nearby segments so a switchback does not send the AI toward another section.
- [ ] Estimate corner speed from curvature and grip. Work backward from tight corners using the car's stopping ability to choose braking points. Tune a clean lap before raising speed.
- [ ] Add forward obstacle checks, safe following distance, side clearance and passing decisions. Abort an unsafe pass before a narrow bend. Recover a stuck car at a clear, previously validated position without gaining checkpoints.
- [ ] Vary pace, braking margin and reaction time for difficulty. Run identical seeds for comparison. Keep the same vehicle limits for all racers.
- [ ] Expand from one opponent to four, then up to 14 using the existing 15 grid slots. Reject duplicate slot use. Limit the selectable field to what later performance tests support.
- [ ] Rank by finished order, then completed laps, ordered gate progress and distance along the current segment. Pass rivals to `set_positions()` and rank to `set_standings()`.
- [ ] Add `tests/ai_race.gd`. Run repeated solo laps on each circuit, then mixed fields. Capture completion rates, stuck recoveries, collisions, invalid laps and frame times.

**Review** — One AI completes three consecutive laps per circuit without recovery. A mixed field completes a race with no permanent blockage or duplicate ranks. Test a player plus four rivals on every circuit before increasing toward 15 total. Record starters, finishers, recoveries, slowest frames and problem corners. Keep untested field sizes unavailable.

## 6. Race flow

- [ ] Extend the solo configuration with Quick Race laps, field size and difficulty. Validate available slots and distinct racer IDs before launching. Keep the current Garage and Tracks selection flow. Offer Free Drive, Time Trial and Quick Race.
- [ ] Extend the phase 4 director and phase 5 test race for Quick Race. Use a single sequence of loading → grid → countdown → racing → finished → results. Support pause during active play and define what restart clears in each state.
- [ ] Hold all racers until GO. Start race elapsed time at GO. Keep the separate flying-lap clock from phase 4. The initial crossing from the grid must never complete a lap.
- [ ] For Quick Race, require missed gates to be recovered in order. Restore a safe pose behind the next required gate. Freeze each finisher's place and elapsed time once. Define a finish timeout and show DNF for remaining drivers if used.
- [ ] Extend the [existing submenu](../scenes/sub_menu.tscn) to handle countdown and racing. Keep quit confirmation. Route Restart and results Retry through the same reset path. Freeze physics, clocks, AI and relevant audio. Keep pause controls responsive. Restore normal processing before changing scenes.
- [ ] Show final position, total time, best valid lap and standings. Add Retry, Change Car/Track and Main Menu. Prevent repeated button presses from loading two scenes.
- [ ] Add `tests/race_flow.gd` for early input, pause mid-lap, restart during countdown, simultaneous finishes, final-lap accounting and repeated scene changes.

**Review** — From F5, choose a car and track, finish a three-lap Quick Race, retry, pause, resume and return to the menu. Repeat with another circuit. Confirm a single results screen and no stale racers, clocks or audio.

## 7. Saves and settings

- [ ] Separate temporary race state from a proposed `scripts/save/profile_store.gd`. Store versioned data under `user://`. Use catalog IDs and circuit keys so changing display names does not orphan records.
- [ ] Save best valid laps by circuit, car and ruleset, plus the last selection. Connect the in-memory records from phase 4 to saved profile data in [main_screen_hud.gd](../scripts/ui/main_screen_hud.gd). Display an empty time for an unseen combination.
- [ ] Connect the pause Settings handler and the main-menu drawer to the same settings model. Preserve pause during editing and return focus on close. Persist existing display settings and add volume by bus, graphics quality, steering sensitivity, camera preferences and key rebinding. Reject conflicting bindings and offer restore defaults.
- [ ] Validate values on load. Write a temporary file, verify it and preserve the last good save before replacement. Handle missing cars, damaged files, unknown versions and write failures without losing a playable session.
- [ ] Add `tests/profile_store.gd` using an isolated test directory. Cover first launch, round trip, faster and slower records, invalid laps, migration, damaged data and independent car/track records.

**Review** — Set a best time, change settings, close the game completely and reopen it. Verify both persist. Test recovery with a deliberately damaged disposable profile and confirm the real profile remains untouched.

## 8. Performance and release

- [ ] Name the target CPU, GPU, resolution, graphics preset and field size before judging performance. The [previous report](phase7/README.md) measured environment-only moving views at 31.9–40.3 FPS on Vega 8. It does not establish gameplay performance.
- [ ] Use [world_performance.gd](../tests/world_performance.gd) for the environment baseline only. Add a rendered gameplay benchmark with repeatable driving inputs. Reuse the same route, camera, cars and weather for comparable tests. Warm up first, then run three measured passes per circuit with one car, five cars where feasible and the largest candidate field. Record excluded combinations and why. Include the crowded start, heavy smoke, tunnel and tight turns.
- [ ] Record average FPS, 95th and 99th percentile frame times, worst hitch, CPU physics time, GPU time, draw calls, memory and loading duration. Proposed acceptance on agreed hardware requires a 95th percentile frame time at or below 16.7 ms in each run. Report the worst run per circuit and field size. Lower the field cap or quality preset and retest failing combinations. Report slow sections alongside averages.
- [ ] Profile before changing quality. For GPU limits, test shadow distance, vegetation detail, car LOD and particles. For CPU limits, test staggered AI planning, route lookup and inactive effects. Recheck collisions and handling after each optimization.
- [ ] Run all existing and new automated tests. Repeat a 20-minute race/restart session and inspect memory growth. Verify 72 car spawns on Alpine, all four circuits, each game mode, display settings and save recovery.
- [ ] Build Linux debug and release exports using [export_presets.cfg](../export_presets.cfg). Check each pack with `godot --main-pack <pack> --script res://tests/export_assets.gd`. Launch the actual executables from a clean directory and finish a race. Check dynamic resources, HUD fonts, profiles, sounds, credits and save paths.
- [ ] Update [README](../README.md), [validation notes](VALIDATION.md) and [performance report](PERFORMANCE.md) with controls, startup flow, exact hardware, build identifier and remaining issues. Review [asset credits](phase7/CREDITS.md), including the flagged #189 restriction, before choosing a distribution roster.

**Review** — Publish a test matrix with measured results and failures. Mark the 60 FPS goal pending if target hardware is unavailable or results miss it. Keep distribution clearance and technical readiness as separate decisions.

## 9. Optional progression

**Decide first** — Choose open access or unlocks, cosmetic or performance upgrades, and whether championship progress can be reset. Preserve the 72-car free-drive roster. Start with a points championship so a currency economy is unnecessary.

- [ ] Define a short series using the four existing circuits. Store the event order, points table, tie-break and DNF policy as data. Display the rules before entry.
- [ ] Add a championship screen showing the next event, standings and completed results. Award points once per event. Define retry behavior before saving results.
- [ ] Extend the phase 7 profile with series progress and a migration for existing players. Resume between events and handle an interrupted result save without double awards.
- [ ] Prototype paint or wheel customization on one compatible model. Duplicate materials per vehicle, preserve light materials and preview changes in the live garage. Record supported options per car.
- [ ] If performance upgrades are wanted, derive effective stats from the stock profile without editing shared resources. Separate modified lap records from stock records and recheck AI balance.
- [ ] Add `tests/championship.gd` covering ties, DNF, retry, reloading between events, duplicate results and clean reset.

**Review** — Complete a series across multiple launches. Verify final points independently. If customization was selected, restore stock appearance and confirm no change leaked into another car or an existing stock record.

## 10. Optional multiplayer

**Decide first** — Choose LAN or internet, host or dedicated server, supported field size, contact rules and disconnect behavior. Recommended first experiment is a private two-player LAN time trial with non-colliding cars.

- [ ] Separate local input, simulation and presentation. Give each racer a stable network ID and one authority for spawn, progress and finish decisions. Keep offline modes independent of networking.
- [ ] Add host/join, version and track compatibility checks, car selection, ready status and unique grid assignment. Reject duplicate ownership and incompatible sessions with a clear message.
- [ ] Synchronize countdown and race time. Send sequenced inputs to the authority, replicate vehicle snapshots, interpolate remote motion and correct local prediction gradually. Test bandwidth and jitter before increasing the field.
- [ ] Let the authority validate gates, laps, recoveries and final order. Keep menu overlays local during online races. Decide how late joins, disconnects, host exit and reconnects affect results.
- [ ] Start with two separate game processes. Test normal LAN, added latency, packet loss and disconnect near the finish. Compare both result screens and logs. Add contact racing only after the non-contact mode is stable.
- [ ] Re-run offline saves, AI and performance checks. Treat public matchmaking, accounts, moderation and hosting costs as separate scope decisions.

**Review** — Two clients start together, finish with identical authoritative results, retry and leave cleanly. Demonstrate disconnect handling and record the tested latency, loss and player count. A LAN pass covers LAN only. For internet play, repeat the review across separate external networks with the chosen hosting setup before claiming online support.

## Phase review record

Copy this block after each phase.

```text
Phase, date, Git revision and uncommitted changes included
Changed files
Commands and log locations
Automated checks passed / failed / skipped
Cars, circuits and hardware actually tested
Manual demonstration and observations
Known issues and unverified cases
Decision — accepted / needs changes / blocked
Next task
```
