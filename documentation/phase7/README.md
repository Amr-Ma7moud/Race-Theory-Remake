# Phase 7 QA · 24 December 2026

**Acceptance pending.** The asset checks passed for the 72-car roster, four circuits, effects and Linux packages. The available Radeon Vega 8 missed 60 FPS. Repeat the benchmarks on the target mid-range GPU before accepting performance. Commercial distribution of the full roster is restricted by #189.

## Validation results

| Check | Observed result |
|---|---|
| [Road and collision](logs/world_collision.log) | 8,704 stations, 14,723 barrier hits, no road misses or reported obstructions after seam retries. All 290 apron and 84 turnout checks passed. All 170 gallery rocks had supported bases. |
| [Racing infrastructure](logs/racing_infrastructure.log) | 15 slots per circuit, 66 boards and 1,629 spectators across the four tracks. Zero cumulative failures. |
| [Rigs](logs/vehicle_rigs.log) and [stats](logs/vehicle_stats.log) | 72 cars passed wheel, hull, box and shadow geometry checks. All 72 profiles passed. |
| [Showroom](logs/showroom.log) and [motion](logs/showroom_motion.log) | All 72 passed selection, framing, wheel and showcase tests. 71 mechanical rigs, 58 steering wheels and 69 lighting profiles. Counts overlap. |
| [Effects](logs/effects.log) | Particle, audio and preview scene checks passed. See the [effects guide](../effects/README.md). |

The collision checks sample road sections and clearance, including the closing join. They cannot certify every off-road contact, wheel path or vehicle swept volume. The [front](front.jpg) and [rear](rear.jpg) sheets contain 144 rendered 480 × 270 views from the [release pack motion run](logs/packed-motion.log). These show the open showcase pose. They do not demonstrate every intermediate pose or interior detail.

## Performance

Godot 4.7.2, Linux, Vulkan Forward+, RADV RAVEN, native 1920 × 1080, render scale 1.0, VSync off. The benchmark covers environment scenes without cars. Each fixed sample follows 20 warm-up frames and times 60 intervals. The moving camera samples every tenth segment at a synthetic pace. One run per view is insufficient to establish sustained performance.

| Circuit | Stations | Fixed FPS, first / second | Sweep FPS | Sweep P95 ms | Slowest ms |
|---|---:|---:|---:|---:|---:|
| Alpine | 2,338 | 30.7 / 32.8 | 31.9 | 40.8 | 45.0 |
| Saltwind | 2,016 | 40.8 / 41.3 | 39.3 | 40.5 | 57.2 |
| Red Gorge | 2,499 | 38.4 / 41.2 | 40.3 | 32.6 | 38.6 |
| Fern Run | 1,851 | 30.1 / 32.6 | 33.7 | 42.5 | 49.7 |

[Eight fixed renders](views.jpg) follow table order. Alpine uses Sunset and Riviera. Other circuits use Driver and Feature. The [fixed log](logs/fixed.log) includes draw calls and primitives. The [moving log](logs/sweep.log) covers 872 timed frames.

## Source and attribution audit

All 72 public Sketchfab model IDs, current uploader names and license slugs were checked through the public API against the [roster](../vehicles/ROSTER.md). The [snapshot](listings.json) records these fields. The [offline check](logs/manifest.log) matched the 70 raw GLBs to their manifest, including SHA-256 and embedded license metadata. The other two models, #066 and #075, use creator archives and have no equivalent GLB manifest hash. Six historical author names differ from current listing names. Both names are preserved in [CREDITS.md](CREDITS.md).

71 listings carry [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The [BMW #189](https://sketchfab.com/3d-models/2005-bmw-m3-e46-gtr-nfs-most-wanted-2999936a393340c0a389c6bd31961a63) adaptation carries [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). Exclude or replace it for commercial use unless separately authorized. The six [Poly Haven sets](https://polyhaven.com/license) are CC0. The [source register](../ASSET_ATTRIBUTION.md) also records the rasterized sign font. Listing metadata does not independently clear manufacturer marks, liveries or underlying game-derived content. Resolve that provenance before public distribution.

## Linux x86-64

Both debug and release executables started headlessly and rendered five frames of the default Alpine scene on the Vega 8. [Startup frames](exports.jpg) show debug above release. Both have darker hillside shadows at startup than the warmed benchmark. Movie recording reported low disk space and completed all frames. [Debug capture](logs/gpu-debug.log) and [release capture](logs/gpu-release.log) are startup checks only.

The standalone templates did not execute the script argument during an initial probe. Godot ran the explicit smoke script against each PCK instead. Both [debug](logs/pack-debug.log) and [release](logs/pack-release.log) packs loaded all four worlds, four effects previews, five sounds, two JSON profiles, and all 72 car definitions, models and hulls. The script logs the editor runtime as “Exported false” because the editor hosts the packed resources. This does not test a release executable running the full catalog. The sandbox restricted the editor debugger socket during packing. Both exports completed. No other platform was tested.

The local build folders are under `.godot/phase7/debug` and `.godot/phase7/release`. Keep each executable with its PCK, CREDITS.md and GODOT-NOTICES.txt. These generated directories are ignored by Git. Recreate notices for future builds with the matching Godot version.

## Reproduce

Use an imported checkout, matching Linux templates and an existing graphical session. Phase 7 used an isolated copy for export to leave the original vehicle files untouched. Run from the project root.

```sh
python3 -B source_assets/download_vehicles.py --check
for test in world_collision racing_infrastructure effects vehicle_rigs vehicle_stats showroom showroom_motion
do
    godot --headless --script "tests/$test.gd" || exit 1
done
mkdir -p /tmp/race-qa/views /tmp/race-qa/cars
godot --audio-driver Dummy --disable-vsync --resolution 1920x1080 -s tests/world_performance.gd -- /tmp/race-qa/views
godot --audio-driver Dummy --disable-vsync --resolution 1920x1080 -s tests/world_performance.gd -- sweep
for mode in debug release
do
    exe="/tmp/race-qa/$mode/RaceTheory"
    mkdir -p "/tmp/race-qa/$mode"
    godot --headless "--export-$mode" Linux "$exe" || exit 1
    "$exe" --headless --quit-after 6 || exit 1
    "$exe" --audio-driver Dummy --quit-after 5 --write-movie "/tmp/race-qa/$mode.png" || exit 1
    godot --headless --main-pack "$exe.pck" --script res://tests/export_assets.gd || exit 1
done
SHOWROOM_CAPTURE=/tmp/race-qa/cars godot --audio-driver Dummy --resolution 480x270 --main-pack /tmp/race-qa/release/RaceTheory.pck --script res://tests/showroom_motion.gd
```
