# Vehicle library

Open [showroom.tscn](../../scenes/showroom/showroom.tscn) and press **F6**. **Left** and **Right** cycle through installed cars in catalog order. **Space** swaps the front and rear views. The selected angle carries over between cars. Set Initial Vehicle ID on the showroom root to choose a starting car. Zero or an unknown ID defaults to the first available entry.

**Left-drag** to orbit around the car and tilt from ground level to overhead. **Scroll** to zoom. **Double-click** to restore the current front or rear preset.

**S** toggles the [performance ratings](PERFORMANCE.md). These are gameplay targets. The showroom does not simulate driving.

**W** starts and stops a rolling and steering demonstration on any car. Switching cars keeps this mode active. **P** toggles the Muscle Car Concept (#012) doors, hood and trunk, the Supra MK IV (#069) folding mirrors and lights, the M3 GTR (#189) doors, the RX-7 FC (#072) pop-up headlights, the W1 (#134) doors and wing, or the Daewoo Lanos (#190) hood and front doors. Press again during motion to reverse. Changing vehicles resets the panels.

![RX-7, W1, E30 and Formula 1 in the wheel and panel preview](motion.jpg)

[Component inventory](COMPONENTS.md) · [Selected roster](ROSTER.md) · [Credits and modifications](../ASSET_ATTRIBUTION.md#vehicles)

[Front views of the original 70 cars](front.jpg) · [Rear views of the original 70 cars](rear.jpg)

[Supra mirrors and lights (#069)](supra-motion.jpg) · [BMW M3 GTR doors (#189)](bmw-doors.jpg) · [Daewoo Lanos (#190)](daewoo-lanos.jpg)

![Datsun and BMW examples](previews.jpg)

## Add a vehicle

1. Put the reviewed, self-contained GLB at `assets/vehicles/vNNN_short_name/model.glb`. Retain its Godot import sidecar. Keep unprocessed downloads in the Godot-ignored `source_assets/vehicles/` directory.
2. Duplicate an existing [vehicle definition](../../resources/vehicles/v066_datsun_280z.tres) in `resources/vehicles/`. Set the unique numeric catalog ID, display name, model path and visual transform. Use metres, +Y up, nose towards −Z and wheels on the floor. Retain the original showroom numbers.
3. Run the showroom and inspect both angles. Check wheel contact, hard edges, glass, reflections and framing. Record the source, changes and configuration in the credits and roster. No per-vehicle scene or code registration is needed.

The catalog scans the top level of `resources/vehicles/` at startup. It skips missing models, invalid entries and duplicate IDs. An export must include these resources and the GLBs because the catalog resolves their paths at runtime. Use the all-resources export option. Exported builds have not been tested.

## Responsibilities

- [VehicleDefinition](../../scripts/vehicles/vehicle_definition.gd) stores metadata and transform corrections. Model paths keep discovery from loading every mesh.
- [Catalog](../../scripts/vehicles/vehicle_catalog.gd) discovers and sorts definitions.
- [Loader](../../scripts/vehicles/vehicle_loader.gd) creates an identity [vehicle root](../../scenes/vehicles/vehicle_base.tscn) and attaches the transformed model. It has no dependency on the showroom or tracks.
- [Showroom controller](../../scripts/showroom/showroom_controller.gd) owns keyboard navigation and selection. It frees the prior instance after a replacement loads and frames successfully. Loading is synchronous and can briefly pause on heavier models.
- [Camera](../../scripts/showroom/showroom_camera.gd) fits visible mesh bounds and reframes on resize. The studio owns lighting and floor geometry. The circuits remain independent.

## Validation

Godot 4.7.2 Forward+ rendered both angles of the original 70 cars at 640 × 360 on Radeon Vega 8 in batches. The original Datsun and BMW examples were captured at 1920 × 1006. Headless checks also covered portrait framing at 540 × 960, wrapping the selection, and release of the previous instance. Those original contact sheets predate rigging. The new motion preview above shows the current controls. The original contact sheets show #012 in its source pose. The [closed default](muscle-closed.jpg) and [open preview](muscle-open.jpg) reflect its current rig. Material quality and detail vary with the source. The loader keeps one active car and may briefly hold two while switching. No driving simulation or active collision is enabled.

## Source downloads

The [manifest](../../source_assets/vehicles/manifest.json) records the original Sketchfab links, authors, licenses, file sizes and SHA-256 hashes. Each raw GLB uses its roster ID as the filename. Godot skips this folder and Git ignores the binaries. The Datsun and BMW (#066 and #075) came from the creator's Blender files and already have showroom definitions.

From the project root, run `python3 source_assets/download_vehicles.py --check` to check the downloaded GLBs offline with Python 3.11 or newer. To resume missing downloads, use `python3 source_assets/download_vehicles.py --prompt` and enter the Sketchfab token at the hidden prompt. The downloader skips installed definitions and validates saved files before requesting more. The check covers file structure and provenance metadata. Visual quality and rights to third-party designs still need review.

## Rebuilding an installed GLB

The [preparation tool](../../source_assets/prepare_vehicles.py) uses Python 3.11+, NumPy, Pillow and SciPy. Run `python3 source_assets/prepare_vehicles.py 89 94` to rebuild just those two showroom models from matching local sources. Reimport in Godot afterward. The [profiles](../../source_assets/vehicle_profiles.json) record approximate visual lengths in metres, source forward axes and omitted node indices. A changed source hash requires a fresh review of the profile.

The converter flattens static geometry, merges compatible surfaces, regenerates tangents through the importer and limits texture dimensions to 1024 px. It removes unsupported secondary detail maps where Godot would sample the wrong UV set. It preserves source geometry density for close inspection. Godot is configured to generate mesh LODs for every model. Track performance and distance transitions still require tests.

The [rig builder](../../source_assets/rig_vehicles.py) groups connected surfaces by proximity to the four tire cylinders. This is a geometric approximation. Check spokes, calipers, wheel arches and brake assemblies at full steering lock before using a model for racing. It validates the triangle count before replacing the runtime GLB. Run `python3 source_assets/rig_vehicles.py 66 75` for the two local Blender exports saved under `source_assets/blender/`. The creator archives and intermediate GLBs are local, ignored binaries. The source files stay outside Godot imports. Regenerate the report with `python3 source_assets/inspect_vehicles.py`.

## Runtime components

- The [shared vehicle](../../scripts/vehicles/vehicle.gd) binds four named wheel assemblies. Each normalized wheel mesh uses its hub as the origin. Optional carrier meshes steer with the hub and remain fixed relative to its steering angle. Body meshes are kept separate. The identity root exposes a coarse box through `create_body_proxy()`. Its caller must attach the returned node to a physics body or free it.
- [WheelAssembly](../../scripts/vehicles/components/wheel_assembly.gd) accepts an absolute steering angle in radians, incremental travel in metres and vertical displacement in metres. It derives roll from travel and wheel radius. The preview uses 0.75 m/s and a ±12° sweep. These are demonstration settings. Suspension forces and tire contact are outside this step.
- [Panel motion](../../scripts/vehicles/components/panel_motion.gd) samples the opening half of the reviewed Showcase clip and applies data-driven lighting profiles from [light_profiles.json](../../resources/vehicles/light_profiles.json) (headlights, taillights, brake lights, and indicators/hazards). The offline [channel converter](../../source_assets/panel_motion.py) moves source keyframes into normalized coordinates and supports rotation hinges, `slide` translations for active wings, and synchronized `SteerWheel` pivots linked to front-wheel steering. See [ANIMATION_PROGRESS.md](ANIMATION_PROGRESS.md) for the complete 72-vehicle animation inventory and status.
- Godot tests covered four wheel assemblies on each of the 72 cars, selection, reset, camera framing, 29 articulated panel rigs, 17 synchronized steering wheels, and 27 data-driven lighting profiles (44 total vehicles with **P** showcase animations). Motion on the remaining 28 merged-geometry cars still needs manual mesh separation if panels are desired.

## Regression test

Run `godot --headless --script tests/vehicle_rigs.gd` to check the four pivots and body proxy on each car. Run `godot --headless --script tests/showroom_motion.gd` for the thirteen motion examples. After importing assets, run `godot --headless --script tests/showroom.gd` from the project root. For a visual pass, set `SHOWROOM_CAPTURE` to an existing directory outside the project and run the test without `--headless`. The test writes front and rear JPEGs by ID. Update the expected count when adding cars.
