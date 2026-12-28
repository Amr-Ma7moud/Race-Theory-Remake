# Reinforcement learning environment

[The worker](../scripts/racing/rl/environment.gd) runs one seeded episode at a time inside Godot. It uses the race controller and ordered lap tracker. The Phase 6 test pilot supplies scripted inputs. Phase 7 adds an in-process trainer and local policy described below.

## Worker contract

Load a circuit into the scene tree, create a worker, and call `setup(world, vehicle_id, traffic)` once. Check the boolean result. The world owns the spawned cars. Free it between workers or isolate workers in separate processes. Wait two physics frames for collision synchronization. Use `reset(seed, max_steps)` before every episode. The seed varies the lateral grid position by up to 0.35 m. The default limit is 36,000 steps. Solo starts in slot 1. Traffic places the Medium waypoint driver in slot 1 and the controlled car in slot 2.

```gdscript
var worker := preload("res://scripts/racing/rl/environment.gd").new()
if not worker.setup(world, 69, true):
    return
await get_tree().physics_frame
await get_tree().physics_frame
var result := worker.reset(41, 180)
while not result.terminated and not result.truncated:
    await get_tree().physics_frame
    result = worker.step([0.0, 0.8, 0.0, 0.0])
```

Each action advances 1/60 s. Use one physics frame per step with moving cars. The array contains steering in [−1, 1], throttle and brake in [0, 1], and a handbrake value activated at 0.5. Analog inputs saturate. Incorrect lengths, nonnumeric values and nonfinite values terminate the episode.

The result dictionary contains `observation`, `reward`, `ticks`, `reason`, `terminated` and `truncated`. Observations use 21 floats clipped to [−1, 1].

| Indices | Signals |
|---|---|
| 0–3 | Forward speed in m/s divided by 100, slip divided by 30, lateral displacement in half-road widths, steering |
| 4–15 | At 0, 12, 35 and 80 m ahead, road direction projected onto local right and forward, then road width in metres divided by 30 |
| 16–20 | Rival within 100 m flag, relative right and forward position in metres and relative right and forward velocity in m/s. All four relative components are divided by 100. Absent rivals produce zeros. |

## Reward and termination

- Each tick costs 0.001. A new impact costs 2 and each tick outside the asphalt costs 0.05.
- Once the car crosses the start line, every new metre of forward progress pays 0.02. Credit is bounded by distance travelled and the next ordered gate. Off-road gains advance the high-water mark without paying rewards.
- A completed lap adds 20 if clean or 5 after an impact or excursion. The reason is `finish`. Reset yields zero reward and repeated steps after completion cannot repeat the finish bonus.
- Failure pays −5 and ends the episode. Causes include invalid action or observation, recovery or lost control, position discontinuity, invalid gate, wrong way, prolonged off-track driving and 480 steps without credited progress. An episode reaching its step budget is truncated with reason `timeout`.

## Phase 6 verification

```sh
XDG_DATA_HOME=/tmp/rt5/rl timeout 110 godot --headless --fixed-fps 60 --script tests/rl_environment.gd
```

Godot 4.7.2, Highland Pass, Toyota Supra #069. [Tests](../tests/rl_environment.gd) passed. Two 180-step fixed-input runs with seed 41 had zero maximum position drift and zero per-step reward error. The tolerances were 0.001 m and 0.00001 reward units on this build. Seed 42 changed the start pose.

The suite rejects invalid controls, checks bounded observations, and exercises 50 resets, idle stall, reversing, teleporting to a later gate, repeated small circles after the timing line and a second finish reward attempt. Circling stalled with −5.45 cumulative reward after the first loop. A separate two-car fixture verified relative observations, a moving Easy opponent and repeatable reset.

A scripted centerline controller completed one clean solo lap in 16,926 ticks with zero impacts and a return of 96.568. The measured loop took 2.954 s, about 5,729 steps/s. This single-worker sample includes scripted steering and observations, batches 60 steps per frame on static geometry, and excludes loading, training and inference. Traffic throughput, cross-platform replay, other circuits and car combinations require separate measurements before setting a training budget.

## Phase 7 · local policy

[Training](../tests/train_rl.gd) uses the cross-entropy method for direct policy search in Godot. The trainer optimizes the undiscounted sum of the worker's rewards. It runs six candidates in each of three generations and fits a new diagonal Gaussian to the best two after each generation. Candidate zero uses the current mean. Sampling is bounded and the spread retains at least 45% of its previous value. The trainer saves the highest-return finisher with zero detected impacts. It refuses to replace an existing file.

The [shipped resource](../scripts/racing/rl/highland_v1.tres) came from seed 719 on Highland Pass with the Supra #069. All 18 training episodes finished. The starting controller earned 102.881 over 10,598 steps. The final selection earned 104.425 over 9,005 steps. These steps include the run from the grid to the timing line. One seed and circuit were deliberately reused for optimization. Generalization checks use other starting offsets and held-out combinations.

### Version 1 contract

The [policy](../scripts/racing/rl/policy.gd) uses seven learned weights on the Phase 6 normalized observation. Steering combines local heading, heading 12 m ahead, the change from 12 to 35 m and lateral displacement. The speed target uses a learned cruise speed and bend penalty, with a learned weight on the 80 m preview. A fixed speed controller converts error to throttle and brake. Handbrake stays off. The first four outputs are environment actions and the fifth is the desired speed in km/h. This is a compact parameterized controller trained from episode returns. It does not use a neural network or imitation data.

The schema string in the resource must match the code. Version 1 uses Godot 4.7.2, a 60 Hz fixed step, default steering sensitivity 1.0 in training and the existing vehicle controller. Bump the version and revalidate if physics, observation normalization or action mapping changes. The player sensitivity setting can affect vehicle response outside the training setup.

[Runtime inference](../scripts/racing/rl/driver.gd) shares observation extraction with the worker. The policy was trained solo. Traffic decisions remain rule-based. Quick Race now uses learned steering and maps the learned target relative to its cruise weight into a 0.90–1.00 multiplier on the shared difficulty profile. The runtime planner generates throttle and brake from that adjusted speed. Training still evaluates the original four actions. No weights were retrained for this change. The traffic supervisor shifts the lateral target and caps speed for following, side clearance and passing. It does not learn from players. No network service or Python packages are required. Invalid policy weights, an incompatible schema or an absent resource trigger the waypoint driver at the selected difficulty. The resource is optional in the all-resources export preset.

### Reproduce

Run from the repository root. Use a fresh candidate path for each training run. A candidate is evaluated by the runtime only after deliberate installation at the path defined by `RL.MODEL`. Keep the validated resource until a replacement passes the same checks.

```sh
mkdir -p /tmp/rt7
XDG_DATA_HOME=/tmp/rt7/train timeout 240 godot --headless --fixed-fps 60 --script tests/train_rl.gd -- /tmp/rt7/candidate.tres
XDG_DATA_HOME=/tmp/rt7/reg timeout 140 godot --headless --fixed-fps 60 --script tests/rl_environment.gd
XDG_DATA_HOME=/tmp/rt7/check timeout 90 godot --headless --fixed-fps 60 --script tests/rl_policy.gd
XDG_DATA_HOME=/tmp/rt7/solo timeout 500 godot --headless --fixed-fps 60 --script tests/ai_circuits.gd -- --rl
XDG_DATA_HOME=/tmp/rt7/golf timeout 160 godot --headless --fixed-fps 60 --script tests/ai_circuits.gd -- --rl --golf saltwind
XDG_DATA_HOME=/tmp/rt7/traffic timeout 500 godot --headless --fixed-fps 60 --script tests/ai_traffic.gd -- --rl
XDG_DATA_HOME=/tmp/rt7/all timeout 420 godot --headless --fixed-fps 60 --script tests/ai_traffic.gd -- --all-rl
```
