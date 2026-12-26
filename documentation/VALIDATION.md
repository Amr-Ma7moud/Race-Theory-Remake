# Validation record

See the [Phase 7 final QA report](phase7/README.md) for current results, build checks and outstanding acceptance criteria. Earlier sections record previous passes.

Godot 4.7.2 stable on Linux. The offline pipeline used Python, NumPy, SciPy, Pillow and ImageMagick outside the resource tree. Blender was unavailable. No generator or runtime script is needed to open the world.

## Checks

- Imported meshes, texture sets and scenes with Godot. The first pass exposed malformed material decimals, corrected before rendering. Early sandboxed editor runs reported debugger socket errors. The final unrestricted import log is the reference.
- Checked every external resource path in the scene and material files. Ran the assembled scene with the headless engine and Vulkan Forward+.
- Compared all asphalt and shoulder OBJ quad corners against the corresponding concave collision triangles, including the wrap back to the first station. All adjacent section ends and lateral seams matched at exported precision. 18,704 triangles, no zero area faces. The shortest doubled triangle area was 2.90 square metres. Centreline length 4,676.11 m. Elevation range 26.15–152.57 m. Peak grade 11.96%.
- First rendered the 260 m benchmark near station 411. Revised sparse foliage, sampled tree bases against the terrain, cleared the gallery, corrected camera axes and replaced distant geometry.
- Static views use temporary scene copies with a single camera selected. Godot Movie Maker captured frames at the project resolution. The screenshots directory contains JPEG conversions of frame two, without colour edits. Overview uses less haze to reveal the layout.
- Circuit/Deck still owns the original road and shoulder collision. The circuits have no controllers or gameplay code. The independent vehicle showroom uses GDScript for model loading and camera framing.

## Outstanding art and QA work

This is a first assembled environment. The nine views cannot certify every roadside contact or tunnel sightline. Inspect the route continuously before integrating vehicles. Check terrain clearance, wall ends, foundations and guardrail transitions, particularly around the switchbacks and gallery.

Tree variety is limited. Large rocks, the tunnel cap, cut slopes and distant ridges can read as faceted or repetitive. Ground materials can change at triangle boundaries. Phase 6 added moving sea normals. The clouds remain static. The gallery lights approximate local illumination without baked bounce. Broadleaf trees, stumps, transit shelters and fuel pumps remain possible future additions.

Original import and nine capture logs contained no errors or warnings. Nine distinct 1920 × 1080 captures were visually inspected. Sunset is the default. Viaduct is the deck view and Riviera is the driver view.

## Phase 01

Each world instances a compressed static body from `scenes/collision/`. Its double-sided triangle shapes follow the imported terrain, barriers, buildings, structures, solid props, detailed tree trunks and rocks. Sea, striping, apron paint, grass, foliage and distant tree cards remain visual. The Alpine apron and turnout now meet the shoulder edges. The hillside was lowered under the turnout and 145 gallery rim rocks were repositioned.

After changing geometry, import in Godot 4.7.2, close the editor and run from the project root with the existing collision scenes present.

```sh
godot --headless -s source_assets/bake_collision.gd
godot --headless -s tests/world_collision.gd
```

Run only the second command to validate. The bake uses world-space section geometry and the serialized MultiMesh rows. Keep section transforms and instance data aligned with the visuals. The test checks exact deck joins through the wraparound, samples both halves of the asphalt per segment, checks vertical clearance from 6 cm to 3 m and casts outward toward barriers at 60 cm height.

| Circuit | Segments | Centreline locations retried | Rail hits | Remaining misses or obstructions |
|---|---:|---:|---:|---:|
| Alpine | 2,338 | 20 | 3,033 | 0 |
| Saltwind | 2,016 | 13 | 4,032 | 0 |
| Red Gorge | 2,499 | 21 | 4,998 | 0 |
| Fern Run | 1,851 | 15 | 2,660 | 0 |

The two half-road passes share the centreline. Rays missed exactly on 69 shared edges. All vertices matched and both 1 mm offset probes hit at each location. All 290 apron and 84 turnout triangle centres passed near-surface checks. All 170 gallery rim rocks passed the lowest-vertex height check against the gallery and terrain. These samples do not certify vehicle handling, continuous visual clearance or every prop contact.

[Rendered checks](screenshots/phase01.jpg) show Alpine grid, portal and turnout, then driver and feature cameras for Saltwind, Red Gorge and Fern Run. Captured at 800 × 450 with Vulkan Forward+ on Radeon Vega 8. Frame rate was not measured.

## Phase 03 · Environment polish

[Review renders](screenshots/phase03.jpg) show the Alpine garages, gallery, coast and verge, then Saltwind, Red Gorge and Fern Run. The decorative batches have 152,350 triangles across 140 cells. A geometry check found no non-finite or zero-area triangles. The 18 gallery lights have distance fading enabled and shadows disabled.

The Phase 02 fixed-camera benchmark was rerun on the same Vega 8 with Godot 4.7.2 Forward+, VSync off and a native 1920 × 1080 viewport. Both columns are fresh samples from this phase, using 20 warm-up frames and 60 measured frames per view. Compare the columns within this run because results vary between sessions.

| View | Before FPS | After FPS |
|---|---:|---:|
| main_world/Sunset | 36.6 | 37.3 |
| main_world/Riviera | 38.5 | 36.9 |
| Saltwind/Driver | 45.1 | 48.0 |
| Saltwind/Feature | 48.1 | 49.2 |
| RedGorge/Driver | 44.4 | 43.8 |
| RedGorge/Feature | 43.5 | 47.2 |
| FernRun/Driver | 34.4 | 35.5 |
| FernRun/Feature | 38.3 | 39.0 |
| Mean | 41.1 | 42.1 |

These short runs show no overall slowdown in the sampled views. They do not establish a speedup or 60 FPS. The garage and tunnel views received visual checks only. Distant ridges still show angular silhouettes.

## Phase 04 · Racing infrastructure

The [circuit guide](CIRCUITS.md#phase-04--racing-infrastructure) records how to rebuild and test the [race structures](screenshots/phase04.jpg). Checks sampled nine ground and headroom points per slot over a 2.0 × 4.3 m footprint, 4.6 m clearance across the finish area, and the Alpine pit route at the centre and ±1.1 m. The 66 new signs were checked for alignment, distance within 1.1 m of the indicated target and line of sight to the panel centre from nine stations upstream. These are static tests. No vehicle or lap validation was run.

The same 1080p Vega 8 fixed views used in Phase 03 were measured again immediately before and after adding the structures. Each view was measured once for 60 frames following 20 warm-up frames. The overall mean was approximately 40.7 FPS in both runs. These results do not establish a stable 60 FPS or cover every grid view. Saltwind Driver rendered 409,472 primitives after the crowd was added, up from 280,986.

| View | Before FPS | After FPS |
|---|---:|---:|
| main_world/Sunset | 38.3 | 36.9 |
| main_world/Riviera | 36.4 | 33.6 |
| Saltwind/Driver | 48.9 | 45.6 |
| Saltwind/Feature | 47.3 | 48.5 |
| RedGorge/Driver | 44.3 | 41.4 |
| RedGorge/Feature | 45.7 | 46.2 |
| FernRun/Driver | 32.2 | 35.7 |
| FernRun/Feature | 32.7 | 37.5 |
