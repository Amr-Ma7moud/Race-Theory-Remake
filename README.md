# Race Theory · Circuit collection

Import project.godot in Godot 4.7.2 stable, let Godot build the mesh and texture cache, then press F5. Use the 3D workspace to explore. Open scenes/world/main_world.tscn, select a Camera3D under PreviewCameras and enable Preview for a fixed view. The running scene has no controls.

The project uses desktop Forward+ at 1920 × 1080. Keep the OBJ files with their import sidecars and native material overrides. The reusable section scenes are positioned in shared world coordinates.

- [World guide](documentation/WORLD_DESIGN.md)
- [Sources](documentation/ASSET_ATTRIBUTION.md)
- [Performance](documentation/PERFORMANCE.md)
- [Checks and limitations](documentation/VALIDATION.md)

## Choosing a circuit

Open a scene below in the Godot FileSystem panel and press **F6** to run that scene. F5 always opens the original Alpine Coastal Highway. For the three additional tracks, use PreviewCameras → Driver, Feature or Overview to inspect fixed views in the editor.

|Scene|Length|Driving challenge|
|---|---:|---|
|[Alpine Coastal Highway](scenes/world/main_world.tscn)|4.676 km|Adapt between coastal straights, switchbacks, bridge and tunnel|
|[Saltwind](scenes/world/Saltwind.tscn)|4.033 km|Carry speed over long banked arcs|
|[Red Gorge](scenes/world/RedGorge.tscn)|4.997 km|Judge braking distance into steep switchbacks|
|[Fern Run](scenes/world/FernRun.tscn)|3.548 km|Place the car for the next corner through linked bends|

![Circuit layouts at the same scale](documentation/circuits.png)

[Track details and rendered views](documentation/CIRCUITS.md)

## Vehicle library

[Vehicle library and showroom controls](documentation/vehicles/README.md) · [Selected models and import status](documentation/vehicles/ROSTER.md)

All 72 cars share one showroom. [BMW M3 GTR](documentation/vehicles/bmw-gtr.jpg) · [Daewoo Lanos](documentation/vehicles/daewoo-lanos.jpg) · Original 70 cars [Front views](documentation/vehicles/front.jpg) · [Rear views](documentation/vehicles/rear.jpg)

[Performance rankings](documentation/vehicles/PERFORMANCE.md) · Press **S** in the showroom to toggle stats.

Run [the shared showroom](scenes/showroom/showroom.tscn) with **F6**. Use **← / →** to change cars and **Space** to alternate front and rear views. Press **W** to preview wheel rotation and steering. Press **P** on #012 for both doors, hood and trunk, #069 for folding mirrors and lights, #189 for doors, #072 for pop-up lights, #134 for doors and the rear wing, or #190 for the hood and front doors. [Component inventory](documentation/vehicles/COMPONENTS.md) · [Motion previews](documentation/vehicles/motion.jpg). F5 still launches Alpine Coastal Highway.
