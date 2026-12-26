# Three additional circuits

Each scene is a self-contained loop. In the editor open the desired scene and press F6. The roads share materials and a common scale with Porto Alto. All challenges come from the geometry and sightlines. There is no scripted difficulty, wind, vehicle physics or track selector.

![All four centreline profiles at the same scale](circuits.png)

## Saltwind

A 14 m wide speedway on a dry basin. The two ends have different radii. A broad banked approach leads into a tighter return, so the entry speed that works at one end may be too high at the other. Peak cross slope from banking reaches 16% before road crown. The stand, light poles and static turbines give reference points on the long straights.

[Driver](screenshots/SaltwindDriver.jpg) · [Banked bend](screenshots/SaltwindFeature.jpg) · [Overview](screenshots/SaltwindOverview.jpg)

## Red Gorge

An 11 m wide climb through red sandstone switchbacks rises nearly 159 m from the lowest to the highest point. The descent tests braking downhill, with a peak absolute grade of 12.75%. Seven approaches have 150, 100 and 50 m boards measured approximately along the centreline to the local curvature peak. They are fixed distance references. Braking points depend on a future vehicle model.

[Driver](screenshots/RedGorgeDriver.jpg) · [Switchback approach](screenshots/RedGorgeFeature.jpg) · [Overview](screenshots/RedGorgeOverview.jpg)

## Fern Run

A 10 m wide forest circuit with 14 changes of bend direction. The centreline spends only about 135 m in total at radii greater than 2 km. Exiting one turn wide can compromise the next entry. Cut banks, tree cover and rolling hills limit forward visibility.

[Driver](screenshots/FernRunDriver.jpg) · [Linked bends](screenshots/FernRunFeature.jpg) · [Overview](screenshots/FernRunOverview.jpg)

## Geometry checks

|Track|Length|Minimum plan radius|Road stations|Collision triangles|
|---|---:|---:|---:|---:|
|Saltwind|4,032.67 m|173 m|2,016|16,128|
|Red Gorge|4,996.83 m|25 m|2,499|19,992|
|Fern Run|3,547.60 m|39 m|1,851|14,808|

Measurements use exported vertices. Radius estimates use the horizontal angle change between adjacent centreline segments. Bend direction counts exclude near-straight samples below 0.001 radians per metre. Every asphalt and shoulder quad matched the corresponding static collision vertices. The checks covered longitudinal and lateral seams, the wraparound join and nonzero triangle areas. The collision surface extends 1.8 m beyond each asphalt edge. The separate WorldCollision body covers barriers, solid roadside objects and terrain. See the [Phase 01 checks](VALIDATION.md#phase-01).

These are environment previews. See [1080p performance measurements](PERFORMANCE.md) for fixed views and camera sweeps on all circuits. Driving tests and full-lap clearance certification remain outstanding. Distant terrain and rock silhouettes remain simplified.

## Phase 04 · Racing infrastructure

[Rendered grids, stands, pit and signs](screenshots/phase04.jpg)

The four world scenes load static `scenes/racing/<world>.scn` assets. Each extends the existing starting stripes and overhead frame. Station 156 marks the finish line. Each grid follows the 15 original staggered marks from station 150 back to 66. Slot 01 is closest to the line. The two columns alternate at 3 metres either side of centre. The checkered surface follows the road crown.

| Circuit | New distance boards | New chevrons | Stand |
|---|---:|---:|---|
| Alpine | 15 | 5 | 137 spectators opposite the garages |
| Saltwind | 12 | 4 | 1,218 spectators on existing terraces |
| Red Gorge | 0 | 6 | 137 spectators on the left bank |
| Fern Run | 18 | 6 | 137 spectators on the right bank |

The new white boards indicate 150, 100 and 50 metres to selected bend centres along the road, rounded to the nearest station. Chevrons sit about 32 m before each selected centre. Red Gorge keeps its existing 21 distance boards. The signs give reference distances only.

### Scene references

- `Racing/Grid/Slot01` through `Slot15` are ground-level Marker3D nodes. Local −Z points forward. Allow for the vehicle origin height before placing a car.
- `Racing/StartFinish` gives the centre and orientation of the line. The ten signal lenses are static. There is no timer, crossing detector or race logic.
- `Racing/Boards` contains a marker per new sign, with station, apex and distance_m metadata. `Racing/Structures` provides collision for the new stand structures, board posts and panels, and start light housing. Paint, spectators and banner graphics remain decorative.
- Alpine's `Racing/PitLane` contains route markers in driving order. The marked lane crosses the existing open shoulder into the garage apron, passes 13 numbered service bays and rejoins the straight. The original parking stripes are hidden. Garage doors remain fixed. Saltwind has a continuous speedway wall. Red Gorge and Fern Run lack a prepared apron. No new pit access was cut into those tracks.

### Rebuild and check

Run these from the project root with Godot 4.7.2 after importing the meshes. The offline bake depends on the current deck layout and the original gantry and Saltwind stand OBJ files. It uses the engine's default font for static lettering. Recheck station references before rebuilding after a route edit.

```sh
godot --headless -s source_assets/bake_racing.gd
godot --headless -s tests/racing_infrastructure.gd
godot --headless -s tests/world_collision.gd
```
