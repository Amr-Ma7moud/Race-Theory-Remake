# Desktop performance · Phase 02

**60 FPS remains unverified on a mid-range discrete GPU.** The local Radeon Vega 8 integrated GPU missed that target. The equal-weight mean across eight fixed camera views increased from 17.1 to 27.0 FPS (+58%). Mean sampled draw calls fell from 135 to 79 and primitives from 774,127 to 499,715. These short runs measure environment scenes with no vehicles.

## Reproduce

Godot 4.7.2 stable, Vulkan 1.4.363 Forward+, RADV RAVEN, Linux. Use a graphical session after importing assets. The benchmark forces a 1920 × 1080 viewport at 1.0 render scale even if the desktop reduces the window height. VSync is disabled. Append `-- /existing/directory` to the first command to save renders after timing each view.

```sh
godot --audio-driver Dummy --disable-vsync --resolution 1920x1080 -s tests/world_performance.gd
godot --audio-driver Dummy --disable-vsync --resolution 1920x1080 -s tests/world_performance.gd -- sweep
```

## Fixed views

Each view ran once per configuration with 20 warm-up frames followed by 60 timed frame intervals. FPS uses elapsed wall time. P95 is the 95th percentile of frame intervals. Draw calls and primitives are Godot's frame counters at the end of the sample. The baseline includes Phase 01 collisions. [Before and after renders](screenshots/phase02.jpg) follow the table order, baseline on the left.

| View | FPS before → after | P95 ms before → after | Draws before → after | Primitives before → after |
|---|---:|---:|---:|---:|
| main_world/Sunset | 15.5 → 21.5 | 84.5 → 74.0 | 240 → 141 | 1097742 → 704958 |
| main_world/Riviera | 14.1 → 22.2 | 87.9 → 71.8 | 182 → 102 | 894302 → 563922 |
| Saltwind/Driver | 21.1 → 37.4 | 63.7 → 39.9 | 92 → 55 | 414082 → 279472 |
| Saltwind/Feature | 21.8 → 27.2 | 58.5 → 55.6 | 58 → 34 | 397856 → 269768 |
| RedGorge/Driver | 18.5 → 28.2 | 72.6 → 53.7 | 119 → 61 | 1116428 → 683300 |
| RedGorge/Feature | 19.5 → 32.4 | 65.5 → 43.4 | 100 → 55 | 954342 → 597962 |
| FernRun/Driver | 13.0 → 25.2 | 94.1 → 59.6 | 167 → 111 | 690835 → 480181 |
| FernRun/Feature | 13.2 → 22.2 | 97.7 → 64.9 | 123 → 75 | 627431 → 418159 |

## Moving camera

The optimized run samples every tenth segment at 1.5 m above the road, looking five segments ahead. The camera advances about 20 m each rendered frame. This stresses culling and detail transitions at a synthetic pace. Use a driving benchmark later for vehicle handling and sustained frame pacing.

| Circuit | Frames | FPS | P95 ms | Slowest ms |
|---|---:|---:|---:|---:|
| MainWorld | 234 | 21.8 | 72.6 | 84.2 |
| Saltwind | 202 | 25.1 | 64.9 | 91.5 |
| RedGorge | 250 | 24.5 | 73.5 | 108.5 |
| FernRun | 186 | 25.9 | 55.8 | 93.0 |

## Settings and tradeoffs

- Global FXAA replaces 2× MSAA. The directional shadow atlas is 2048 with low-cost filtering. These project settings also affect the showroom. Circuit sunlight uses two splits over 145 m. Track paint and skid marks no longer cast shadows. SSAO is off for circuit cameras, reducing contact shading.
- Alpine and Fern Run switch detailed fir cells to three intersecting textured cards per tree around 365 m with a 15 m margin. Keep the far and near MultiMesh transform buffers identical when editing tree placement. The 56 extra far cells add about 1.5 MiB of serialized transforms. Trunks stop at 410 m.
- Fern Run and Red Gorge grass stops at 315 m and rock cells at 750 m and 850 m respectively, with a 20 m margin. Visibility ranges use cell centres. Distant transitions may be visible, especially in overview cameras. All collision meshes remain active.
- Foliage and selected terrain materials use linear mipmaps without anisotropic filtering. Asphalt keeps anisotropic filtering. Fine edges and oblique terrain textures can look softer.
- The measurements combine all changes. Individual savings cannot be attributed to a single setting. Repeat both runs on the target discrete GPU before accepting the 60 FPS goal.
