# AI racing plan

These seven phases expand [AI opponents and race flow](GAMEPLAY_ROADMAP.md#5-ai-opponents). Stop after each phase for review. Report the changed files, exact test commands, observed results, failures and remaining limits.

All three drivers supply steering, throttle, brake and handbrake to [the same vehicle controller](../scripts/driving/car_controller.gd) on physics ticks. The controller applies the car's actual limits. Race progress comes from ordered gates, independently of the driver's target. Waypoint, Racing Line and Reinforcement Learning (RL) are driving methods.

## Current Quick Race difficulty

Select **Drive → Quick Race**. Difficulty sets pace independently of AI Driver. Medium and Mixed are the defaults. Mixed alternates Waypoint and Racing Line. Choosing RL still requires the local model. The earlier phases below are historical snapshots. Their method-specific speed limits and lap times predate this change.

| Difficulty | Player grid position | Target ceiling | Max throttle | Planned braking | Preview |
|---|---:|---:|---:|---:|---:|
| Easy | First | 68% | 70% | 65% | 0.20 s |
| Medium | Second | 90% | 92% | 90% | 0.13 s |
| Hard | Third or last in a two-car race | 100% of tuned speed | 100% | 93% | 0.09 s |
| Impossible | Last | 100% of tuned speed | 100% | 95% | 0.08 s |

The setup screen shows the starting position for the selected field size. The player's internal ID stays 1 even when starting at the back. Hard and Impossible use a longer lookahead and compute steering from speed, target angle and the car's available yaw rate. On these tiers the RL driver keeps its learned speed preference and constrains steering to within 0.06 of the racing-line steering command. No retraining is required.

### Rival cars

Quick Race excludes the player's model. The closest match leads a shortlist of eight cars based on top speed, acceleration, handling and braking. The remaining choices come from that shortlist without replacement, seeded by circuit, player car and difficulty. Retry keeps the grid. Results show each model below its driver. The catalog check covers all 1,152 combinations of 72 player cars, four circuits and four tiers with four unique opponents.

Rivals receive private copies of their stats. Class matching limits extreme differences at the top and bottom of the catalog. Hard and Impossible apply further tuning based on the player's stock speed. For cars rated at 220 km/h or less the top speed targets are 96% and 98.5% of the player rating to leave room to pass on flat-out circuits. For cars rated at 420 km/h or more they are 104% and 120%, capped at 500 km/h. The middle range interpolates smoothly. Impossible can also reduce sprint time by up to 45% and stopping distance by 40% from the class-adjusted values, and adds up to 18 handling points. The player keeps stock stats. The tune stays fixed regardless of position.

When the player closes on an Impossible rival before a bend, that driver can cover the inside for 0.65 s with a 3 s cooldown. Passing, close traffic and side-by-side running take priority. The decision test checks the inside direction, proximity guard and cooldown.

### Finish and timing

On the physics tick when the player finishes, Quick Race stops vehicle audio and opens the results. Each actual crossing keeps its recorded time. For unfinished rivals, the field adds remaining distance divided by average race speed to elapsed time. Distance includes completed laps and gate-validated progress around the current lap. Before a rival has covered one metre, the player's overall pace provides a fallback. The leaderboard marks projections with `~` and sorts them behind all finishers. Best laps always come from actual crossings. Retry resets estimates and restarts the countdown.

[Race pace](../scripts/racing/race_pace.gd) uses the vehicle's configured top speed, handling, steering authority and stopping distance. The speed planner estimates corner speeds and works backward to determine braking points. Drivers can brake fully when necessary. Four reproducible corner margins (0%, 1%, 3%, 4.5%) vary commitment across grid slots. The margins fade on fast straights. A driver will only reach the ceiling if the road and traffic allow it. The player and car data are unchanged. The Supra's 500 km/h rating is an arcade setting.

The driver chooses steering. Waypoint follows the centerline, Racing Line follows lateral offsets, and RL uses learned steering plus a relative bend adjustment. The shared planner supplies final throttle and brake commands. Traffic detection extends beyond 100 m when stopping distance requires it. The pass counter tracks a rival moving from at least 9 m ahead to more than 9 m behind, even if the passing target changes mid-maneuver.

### Five-car race checks

The chase test puts a stock Koenigsegg One:1 with a Hard Racing Line pilot on pole. Four different Impossible cars start behind. The test requires a pass and a rival victory. The regular five-car fixture uses a Supra with the selected tier's grid position. These tests let every entrant cross the line independently of the Quick Race forecast.

### Barrier contact

Quick Race applies the same wall physics to the player and every AI. A single light scrape retains the normal collision response. Contact beyond 0.05 s adds friction that increases until 0.18 s. For an isolated hard hit, the extra drag removes up to 72% of the speed above 8 m/s and limits acceleration for up to 1.7 s. Sustained contact raises those limits to 80% and 2.2 s. The normal collision response still applies first. The strongest hit per tick sets the response so multiple collision shapes at a seam cannot stack the extra loss. Reset and recovery clear the effect. Vehicle contact, Free Drive and Time Trial use their existing responses.

The FernRun check uses a stock Koenigsegg One:1 with automatic steering, constant full throttle and no braking. Every car runs to the finish. The previous run used the harsher isolated impact response with the same AI settings. These are controlled comparisons, not human win rates.

| Difficulty | Previous place | Current place | Current time | Current wall impacts |
|---|---:|---:|---:|---:|
| Easy | 1 | 1 | 70.619 s | 10 |
| Medium | 2 | 1 | 71.825 s | 10 |
| Hard | 4 | 3 | 69.212 s | 9 |
| Impossible | 5 | 5 | 71.956 s | 10 |

### Pace checks

The solo measurements isolate the pace settings with the specified vehicle. The separate `--flying` test records the best of three consecutive laps from a grid start. In the Koenigsegg One:1 the best Impossible Saltwind times were 31.920 s (Waypoint), 31.923 s (Racing Line) and 32.167 s (RL).

Godot 4.7.2 headless, one timed lap from a grid start per combination. Racing Line results show seconds and peak km/h. All three methods completed the five car and track cases at each level (60 laps), with no impact signals, recoveries or RL fallback. Each method improved with each difficulty increase in all five cases.

| Vehicle and circuit | Easy | Medium | Hard | Impossible |
|---|---:|---:|---:|---:|
| Supra · FernRun | 90.851 / 293.3 | 64.240 / 364.4 | 53.273 / 413.3 | 51.262 / 450.5 |
| Supra · Highland | 97.122 / 339.1 | 69.416 / 429.1 | 57.307 / 499.7 | 54.770 / 500.0 |
| Supra · Saltwind | 56.704 / 340.0 | 41.819 / 450.0 | 35.106 / 500.0 | 33.531 / 500.0 |
| Supra · RedGorge | 110.443 / 340.0 | 80.954 / 443.2 | 70.194 / 473.7 | 65.929 / 500.0 |
| Golf · Saltwind | 110.329 / 137.4 | 85.456 / 181.8 | 80.237 / 194.0 | 78.666 / 199.0 |

```sh
export XDG_DATA_HOME=/tmp/rtpace/recheck
for tier in Easy Medium Hard Impossible; do
  godot --headless --fixed-fps 60 --script tests/ai_traffic.gd -- --reckless "$tier" fern_run
done
godot --headless --fixed-fps 60 --script tests/barrier_contacts.gd
godot --headless --fixed-fps 60 --script tests/car_contacts.gd
for track in fern_run main_world saltwind red_gorge; do
  godot --headless --fixed-fps 60 --script tests/race_pace.gd -- 69 "$track"
  godot --headless --fixed-fps 60 --script tests/race_pace.gd -- 126 "$track" --flying
done
godot --headless --fixed-fps 60 --script tests/race_pace.gd -- 58 saltwind
godot --headless --fixed-fps 60 --script tests/ai_traffic.gd -- Hard
godot --headless --fixed-fps 60 --script tests/ai_traffic.gd -- Impossible
godot --headless --fixed-fps 60 --script tests/ai_traffic.gd -- --chase
godot --headless --fixed-fps 60 --script tests/ai_traffic.gd -- --chase --three-laps fern_run saltwind
godot --headless --fixed-fps 60 --script tests/ai_traffic.gd -- Medium fern_run saltwind
godot --headless --fixed-fps 60 --script tests/ai_traffic.gd -- Easy --cautious --late fern_run saltwind
godot --headless --fixed-fps 60 --script tests/ai_traffic.gd -- Medium --cautious --late fern_run saltwind
godot --headless --fixed-fps 60 --script tests/ai_traffic.gd -- Medium --cautious fern_run saltwind
godot --headless --fixed-fps 60 --script tests/ai_traffic.gd -- Easy saltwind
godot --headless --fixed-fps 60 --script tests/ai_traffic.gd
godot --headless --fixed-fps 60 --script tests/traffic_decisions.gd
godot --headless --fixed-fps 60 --script tests/racing_line.gd
godot --headless --fixed-fps 60 --script tests/race_field.gd
godot --headless --fixed-fps 60 --script tests/race_flow.gd
godot --headless --fixed-fps 60 --script tests/rl_quick_race.gd
```

The single-tier traffic checks use four rivals at the selected difficulty. The separate overtaking fixture pairs slower Easy waypoints with Hard racing-line rivals and requires a pass. All fixtures use an automated player. Following gaps are 0.75 s through Hard and 0.45 s on Impossible. Impossible can use up to 4.5 m of lateral offset when road width allows. A driver with a passing lane aims for 0.55 s on Easy through Hard and 0.28 s on Impossible. Waypoint rivals can initiate passes above Easy. Against another moving AI they wait for a closing speed above 2 m/s before committing. Equal-tier races can legitimately finish in grid order.

## 1. Easy waypoint driver

Use [CircuitRoute](../scripts/racing/circuit_route.gd) to target a point ahead on the road centerline. Search locally after initial placement so nearby switchbacks cannot steal the target. Steer toward the point and regulate speed conservatively. Run a standalone headless test with Highland Pass (`main_world`, called Alpine in older tests), Supra #069 and [LapTracker](../scripts/racing/lap_tracker.gd). Leave the player scene and menus unchanged.

**Review gate** — Start from the grid and complete one valid timed lap without recovery. Fail on timeout. Report lap time, invalidations and recoveries. The first finish crossing starts timing.

## 2. Shared race session

Extend the [race director](../scripts/racing/race_director.gd) with an internal race configuration. Give each entrant a unique grid slot, driver and tracker. Release everyone on the same tick. Rank by finish order, then completed laps, ordered gates and distance along the current segment. Break ties deterministically. Keep the camera, input and HUD bound to the player.

**Review gate** — Test duplicate slots, early starts, side contact, rear impacts, blocked starts, missed gates and simultaneous finishes. Verify unique ranks, no barrier penetration and no progress gained through recovery. Recheck Free Drive and Time Trial.

## 3. Racing line follower

Generate lateral offsets within the asphalt boundaries, leaving room for the vehicle. Smooth the path through corner entry, apex and exit. Calculate safe corner speeds from curvature and grip, then work backward using braking ability so the car slows before each bend. Cache the path per circuit and speed targets per vehicle configuration.

**Review gate** — Run both drivers with the same car on Highland Pass for three consecutive valid laps each without recovery. Compare median lap times, incidents and speed traces at difficult bends. Investigate any corner where the faster target causes repeated contact.

## 4. Traffic and circuit validation

Give both drivers obstacle detection, following gaps, side clearance and safe recovery behind the next required gate. Easy can yield and follow. Racing Line can choose a passing side and abandon a pass when space closes.

**Review gate** — Repeat the three-lap solo gate on every circuit for both drivers. Test a player plus four rivals on each circuit, including mixed fields. Record finishers, stuck events, impacts, invalid laps, recoveries and frame times. Require no permanent blockage or duplicate ranks. Increase toward 14 rivals only as rendered performance and clean finishes allow.

## 5. Quick Race

Expose validated field sizes, lap counts and driver choices in the existing selection flow. Add countdown, race clock, live standings, finish order, results, retry and return to menu. Freeze all entrants and clocks on pause. Keep Time Trial records separate.

**Review gate** — Launch from the main menu, finish three laps, retry, pause, resume and change car and circuit. Confirm one results screen, correct times and no stale racers or audio.

## 6. RL training environment

Run seeded episodes in headless Godot. Observe local road direction and width ahead, speed, slip, lateral offset and nearby traffic. Return bounded controls. Reward forward progress through ordered gates and clean finishes. Penalize collisions, off-road driving and stalling. End episodes on finish, timeout or unrecoverable failure. Train offline, beginning with solo laps before traffic.

**Review gate** — Replay fixed inputs after reset and compare trajectories within a documented tolerance. Check observations and actions for invalid values. Test reversing, circling, shortcutting and repeated resets for reward exploits. Benchmark simulation throughput before allocating a training budget.

## 7. RL evaluation and deployment

Train a policy, starting with PPO as a candidate. Reserve unseen car and circuit combinations for evaluation. Version the model together with observation normalization, action mapping and physics settings. Run inference locally. Disable the option when the model is unavailable and fall back to a validated driver on runtime failure.

**Review gate** — Compare all three drivers on matched seeds and held-out combinations. Report completion rate, median valid lap time, collisions per lap, recoveries, inference latency and rendered frame times. Require the same solo and traffic gates as phase 4 plus a successful fallback test before exposing RL in Quick Race.

## Parallel work

After phase 1 approval, race-session work and solo racing-line development can proceed independently if approved together. Phase 4 needs both. After phase 4, Quick Race UI and the RL environment can run in parallel. RL deployment requires both the environment and the race flow. Run performance measurements in isolation.

## Phase 1 evidence · pending review

Run `XDG_DATA_HOME=/tmp/race-easy timeout 55 godot --headless --script tests/ai_race.gd` from the project root. Godot 4.7.2 completed two separate Supra runs from Slot01 in 207.512 simulated seconds per timed lap. Each reached 85.0 km/h with a maximum absolute centerline offset of 3.00 m. Neither reported impacts or recoveries. The second run also checked the initial timing state, three sectors and zero invalidation events across the 30-gate route.

The [Easy driver](../scripts/racing/waypoint_driver.gd) targets 48–85 km/h according to the heading change 32 m ahead. The [test](../tests/ai_race.gd) batches 60 fixed steps per physics frame against static geometry. This validates one car and circuit in isolation. Traffic, live frame times and player-facing mode selection remain untested.

## Phases 2 and 3 · implementation notes

The internal race entry point is available on a loaded Free Drive scene. Pass a positive lap count and a roster to `director.prepare_race`. The player owns slot 1. Opponents may repeat a vehicle but each needs a distinct slot. Omitting the driver selects Easy. For example, a developer can start a single Racing Line rival after the scene is ready.

```gdscript
var line := preload("res://scripts/racing/racing_line_driver.gd")
if director.prepare_race(1, [{"slot": 2, "vehicle_id": 69, "driver": line}]):
    director.release_grid()
```

The grid holds until release, including after restart. The clock runs from release. The first finish crossing starts the lap. Missing a gate triggers recovery behind the required gate, keeping elapsed time and cleared gates. If the search finds no free pose, the car stops where it is. Finishers lose collision until reset. Exact ties use the lower slot number. The HUD shows the player's rank, elapsed time and rival positions. Menu selection, countdown and results belong to phase 5.

Contact shares closing speed along the impact normal according to mass. Each body tests its own movement against barriers. The [line generator](../scripts/racing/racing_line.gd) smooths offsets up to 2 m either side of center, reserves 2 m at the asphalt edges and estimates grip from handling. It calculates corner speeds and propagates braking limits backward around the loop. Each route caches its geometry and vehicle speed profiles.

### Headless verification

Run from the project root with Godot 4.7.2. Keep save data isolated, particularly for the lap tracker suite which clears records.

```sh
XDG_DATA_HOME=/tmp/race-grid timeout 180 godot --headless --fixed-fps 60 --script tests/race_field.gd
XDG_DATA_HOME=/tmp/race-easy/contact godot --headless --fixed-fps 60 --script tests/car_contacts.gd
XDG_DATA_HOME=/tmp/race-easy/contact godot --headless --script tests/driving.gd -- 69
XDG_DATA_HOME=/tmp/race-easy/contact godot --headless --script tests/barrier_contacts.gd
XDG_DATA_HOME=/tmp/race-solo timeout 120 godot --headless --script tests/lap_tracker.gd
XDG_DATA_HOME=/tmp/race-line timeout 150 godot --headless --script tests/racing_line.gd
```

The five two-Supra contact scenarios passed, including a blocked launch and a 50 m/s impact into a car against a wall. The Supra driving regression, 155 rail checks across four circuits and solo lap tracker suite passed. The invalid-route fixture deliberately produces a Time Trial fallback warning.

| Highland Pass · Supra #069 | Lap 1 (s) | Lap 2 (s) | Lap 3 (s) | Median (s) | Peak (km/h) |
|---|---:|---:|---:|---:|---:|
| Easy | 207.512 | 207.493 | 207.494 | 207.494 | 85 |
| Racing Line | 110.048 | 109.775 | 109.774 | 109.775 | 160 |

Each driver completed three consecutive solo laps with zero detected impacts, recoveries or invalidations. Lap 2 speeds at station 770, sampled 30 m before, at and 30 m after the bend, were 63.1, 48.0 and 74.2 km/h for Easy and 119.9, 102.3 and 112.8 km/h for Racing Line. The different speed caps contribute to the gap. These tests do not isolate the benefit of the path alone.

Traffic decisions, large pileups, mixed vehicle masses, other car and track combinations and rendered frame times remain unverified.

The one-lap Highland Pass grid test passed with two Supras, using Easy in the player slot after checking real throttle input at launch. Both finished from the common start in 208.949 s and 209.457 s respectively. Separate scripted crossings tested a missed gate, exact ties, unequal finish fractions within one tick and restart. The initial tie fixture advanced only one clock during a missed checkpoint. Advancing both clocks consistently fixed the fixture. Phases 2 and 3 await review.

## Phase 4 · traffic and recovery

[Traffic](../scripts/racing/traffic.gd) measures each active entrant's position along the route, sideways offset, speed and body dimensions. Distance wraps across the finish. Each driver reads the same set of positions before rivals move. Easy maintains a following gap. Racing Line compares its intended pace with the car ahead, checks both sides and previews the road up to 65 m ahead. It can abandon a pass before a bend or wait until it has room to merge. Pass counts track a selected rival falling more than 9 m behind. They do not count every change of rank.

A rival making less than 0.8 m/s forward progress for four seconds while traffic permits more than 6 km/h requests the existing guarded recovery. A car intentionally queued behind a stopped racer can wait indefinitely. Easy does not overtake. Obstacle sensing covers active racers. Track boundaries come from the route and physics.

### Reproduction

```sh
XDG_DATA_HOME=/tmp/rt4 timeout 420 godot --headless --script tests/ai_circuits.gd
XDG_DATA_HOME=/tmp/rt4/debug timeout 60 godot --headless --fixed-fps 60 --script tests/traffic_decisions.gd
XDG_DATA_HOME=/tmp/rt4 timeout 180 godot --headless --fixed-fps 60 --script tests/race_field.gd
XDG_DATA_HOME=/tmp/rt4/mix timeout 420 godot --headless --fixed-fps 60 --script tests/ai_traffic.gd
```

The solo test completed 24 timed laps in eight three-lap runs with no detected impacts, recoveries or invalidations. The decision fixtures checked traffic across the finish seam, side selection, blocked lanes and bend aborts. On Highland Pass, Racing Line passed a parked Supra without an impact signal. Easy stopped 6.51 m away measured between car origins. A simulated stuck car recovered behind its previous position without advancing the required gate. The two-car grid regression passed.

Five-car races use Supra #069 in every slot. An independent Racing Line pilot supplies player input. Slots 2 and 4 use Easy and slots 3 and 5 use Racing Line. The test checks the ranking every physics tick, with one lap per circuit. Headless frame times include simulation and engine scheduling. They do not measure GPU performance.

Early runs finished in grid order because following speed suppressed passing decisions. Using intended pace enabled passing. Two contacts on FernRun then revealed premature merges. The revised clearance check includes relative stopping distance.

| Circuit | Solo Easy median (s) | Solo Line median (s) | Finishers | Recorded passes | Headless p99 (ms) | Slowest frame (ms) |
|---|---:|---:|---:|---:|---:|---:|
| FernRun Pass | 163.078 | 85.699 | 5/5 | 2 | 3.430 | 8.257 |
| Highland Pass | 207.494 | 109.775 | 5/5 | 2 | 2.847 | 7.255 |
| Saltwind Coast | 170.860 | 90.821 | 5/5 | 2 | 2.794 | 7.403 |
| RedGorge Canyon | 229.105 | 121.792 | 5/5 | 2 | 2.668 | 8.252 |

The final mixed runs finished in slot order 1, 3, 5, 2, 4 on each circuit. All four runs recorded zero impact signals, invalidations, recoveries, ten-second stalls, stuck events and duplicate ranks. Light contact below the impact threshold can go unreported. No other vehicle or field size above five has passed this gate.

### Rendered grid check

```sh
XDG_DATA_HOME=/tmp/rt4/render timeout 120 godot --windowed --resolution 1280x720 --disable-vsync --audio-driver Dummy --fixed-fps 60 --script tests/traffic_performance.gd
```

On Radeon Vega 8 with Forward+ and Balanced, the rear-facing Highland Pass start averaged 32.40 FPS over 120 frames after 25 warmup frames. The 95th percentile was 40.35 ms and the maximum was 44.12 ms. Although the requested window was 1280×720, the viewport texture reported 1920×1080 at scale 1.00. The first run averaged 29.96 FPS and emitted resource warnings at exit. The second run released the scene and allowed the mixer to stop before exiting cleanly. This short launch does not establish full-race frame rates. Keep five cars as the largest tested field pending optimization and review.

## Phase 5 · Quick Race

Choose a vehicle in Garage and a circuit in Tracks, then select **Drive → Quick Race**. Choose 1–5 laps and 1–4 opponents. All entrants use the selected vehicle. Easy uses waypoints, Racing Line uses the calculated path and Mixed alternates them starting with Easy. With one rival, Mixed gives Easy. Defaults are three laps and four mixed rivals. Choices last for the running session.

The grid holds for three seconds. The race clock starts at GO and the initial line crossing starts the first lap. The finish order freezes as cars cross. Results now open immediately with estimated totals for unfinished drivers, as described above. Restart and Retry clear all race times, positions and driver state, then replay the countdown. Time Trial records are independent. A failed grid setup falls back to Free Drive with a notice.

### Verification

```sh
XDG_DATA_HOME=/tmp/rt5 timeout 80 godot --headless --script tests/main_screen_hud.gd
XDG_DATA_HOME=/tmp/rt5/regression timeout 120 godot --headless --fixed-fps 60 --script tests/lap_tracker.gd
XDG_DATA_HOME=/tmp/rt5/flow timeout 300 godot --headless --fixed-fps 60 --script tests/race_flow.gd
```

Godot 4.7.2 passed the HUD and lap tracker regressions, including the intentional invalid-route warning. The flow test entered through the main menu, held early input, paused during countdown and racing, restarted and ran a five-car FernRun race. A scripted pilot supplied player controls for three physical laps, finishing in 260.727 s. In this historical test, the old timeout delayed results until 270.733 s. Retry cleared best times, an issue caught and corrected in the first run. The test then used a simulated second finish to check the Garage return, changed to Golf #058 on Saltwind Coast, launched a two-car grid and confirmed quit. Time Trial records remained unchanged.

A separate headless check completed one Saltwind Coast lap with Golf #058 in both slots. The automated player finished in 97.614 s and the Racing Line opponent in 98.657 s. Change Track opened the Tracks drawer.

Rendered inspection covered the Drive drawer, setup controls, countdown and results on Radeon Vega 8. The results preview used fixture times. Rechecking the glass buttons after moving text above the background confirmed readable labels. This was an automated walkthrough, with no manual race or broad vehicle compatibility claim.

## Phase 6 · training environment

[RL worker contract and verification](RL_ENVIRONMENT.md) documents seeded episodes, actions, observations, scoring, termination and throughput. The environment runs inside Godot with solo or one-rival observations. The test pilot is scripted. Phase 7 still needs the trainer integration, learned policy, held-out evaluation and fallback before RL can appear in the menu.

## Phase 7 · trained policy and Quick Race

Select **Drive → Quick Race → AI Driver → RL**. The existing Mixed option still alternates Easy and Racing Line. RL is offered only if the [local model](../scripts/racing/rl/highland_v1.tres) loads and validates. A runtime failure switches the affected driver to Easy. Results show the active method. [Training, features, artifact version and reproduction commands](RL_ENVIRONMENT.md#phase-7--local-policy) describe the seven-weight policy and its rule-based traffic support.

### Matched solo evaluation

Each cell is the median in seconds from three consecutive valid laps. Seed 889 sets the same grid offset for all Supra drivers and seed 878 does the same for the Golf. Only the Highland Pass Supra was used for training, at seed 719.

| Circuit and car | Easy | RL | Racing Line |
|---|---:|---:|---:|
| FernRun Pass · Supra | 163.081 | 119.550 | 85.698 |
| Highland Pass · Supra | 207.496 | 148.667 | 109.774 |
| Saltwind Coast · Supra | 170.860 | 118.869 | 90.820 |
| RedGorge Canyon · Supra | 229.100 | 163.550 | 121.792 |
| Saltwind Coast · Golf | 170.880 | 119.065 | 90.837 |

All three methods completed 15/15 laps each, with 0 detected impacts per lap, 0 recoveries and 0 invalidations. The RL test rejects fallback. The speed limits differ, so these times measure the complete drivers. One offset per car and only two vehicles limit the strength of the comparison.

### Traffic evaluation

The independent slot 1 pilot used Racing Line. Each circuit ran once with two Easy and two RL opponents and once with four RL opponents. All cars were Supra #069. These one-lap tests continue until the entire field finishes, independently of the Quick Race results timer.

| Circuit | Mixed finishers | Mixed tracked passes | Four RL rivals, finishers | Four RL rivals, tracked passes |
|---|---:|---:|---:|---:|
| FernRun | 5/5 | 2 | 5/5 | 0 |
| Highland | 5/5 | 3 | 5/5 | 0 |
| Saltwind | 5/5 | 3 | 5/5 | 0 |
| RedGorge | 5/5 | 3 | 5/5 | 0 |

All 40 entrants finished, including 24 RL entrants. No impact signals, recoveries, invalidations, stuck events, ten-second stalls, duplicate ranks or policy fallbacks were detected. The counter only tracks selected pass targets cleared by 9 m. Low-speed contacts may be below the impact signal threshold.

### Integration and rendering

```sh
XDG_DATA_HOME=/tmp/rt7/ui timeout 100 godot --headless --fixed-fps 60 --script tests/rl_quick_race.gd
XDG_DATA_HOME=/tmp/rt7/ui timeout 90 godot --headless --script tests/main_screen_hud.gd
XDG_DATA_HOME=/tmp/rt7/render timeout 120 godot --windowed --resolution 1280x720 --disable-vsync --audio-driver Dummy --fixed-fps 60 --script tests/traffic_performance.gd -- --rl
```

The rendered Highland grid launch used four RL opponents with the existing internal field harness. Radeon Vega 8, Forward+, Balanced, reported viewport 1920×1080 at scale 1.00. Across 120 frames after warmup the mean was 32.68 FPS, p95 37.52 ms and max 40.44 ms. This does not establish full-race rendering performance or justify expanding beyond four opponents.

An isolated 1,000-call policy test measured 7 µs median, 12 µs p95 and 38 µs maximum for action evaluation alone. This excludes sensing, physics and rendering. Tests passed for invalid weights, version mismatch, nonfinite inputs, missing resources, fallback driving and the Phase 6 environment. The menu test selected RL, launched four rivals, injected a missing live policy and verified Easy fallback, result labels using a simulated finish and retry. Waiting for audio release in wall time resolved shutdown warnings in the accelerated test. The existing main menu regression passed.
