# Connect Drive to your race scene in Godot 4.7

Your first milestone is a parked car on the starting grid. Choose a car and circuit, press **Drive**, and see the selected car from behind with the circuit's lighting and a working minimap. Press **Esc** to return. Driving physics comes after this check.

The menu already previews a car and track. When Godot changes scenes, that preview disappears. [GameSession](../scripts/ui/game_session.gd) keeps the two selection IDs alive. The new scene uses those IDs to load fresh instances. You don't need an Autoload or a separate scene per circuit.

## 1. Prepare your existing scene

Open [scenes/race.tscn](../scenes/race.tscn). Keep the lowercase names. GDScript node paths are case-sensitive.

1. Drag **SpeedHUD** directly onto the **race** root. Confirm it is a sibling of **car** before deleting the now-empty **CanvasLayer**. SpeedHUD already has its own CanvasLayer.
2. Select **car**, press **Ctrl+A**, add a **Camera3D**, and rename it **ChaseCamera**. The script will position and activate it.
3. Leave **scene** and **car** as Node3D nodes with their default transforms. Save with **Ctrl+S**.

```text
race (Node3D)
├── scene (Node3D)
├── car (Node3D)
│   └── ChaseCamera (Camera3D)
└── SpeedHUD (instance of speed_hud.tscn)
    └── Display (inside the instance)
```

You won't see Display in the collapsed instance. Leave it alone. At runtime, **scene** holds the track, and **car** holds the camera and selected model. Keeping the camera on the anchor lets you swap models without losing the camera.

## 2. Let the HUD receive the loaded track

Open [scripts/ui/speed_hud.gd](../scripts/ui/speed_hud.gd). Add this new function below `_ready()` at the same indentation level. Keep the existing functions.

```gdscript
func bind_track(track: Node3D) -> void:
    _route.clear()
    _build_map(track)
    queue_redraw()
```

Godot runs children's `_ready()` before their parent's. Display currently checks its grandparent for `Circuit/Deck/Collision` and `Racing/StartFinish`. In your scene that grandparent is **race**, and the track hasn't loaded yet. We'll call this function with the actual track once it exists, before setting the player marker.

## 3. Share the menu's lighting

Open [scripts/ui/main_screen_scene.gd](../scripts/ui/main_screen_scene.gd). Find the existing `_apply_dusk_atmosphere` function. Add **static** to its declaration so it reads

```gdscript
static func _apply_dusk_atmosphere(track: Node3D, key: String) -> void:
```

Keep its entire body and the existing menu call. This function only needs the track and its key, so the race can reuse it without instantiating the menu. It adjusts sky, fog and sunlight. The menu's extra showcase lights stay in the menu. For the original track lighting, skip this step and omit the `Preview._apply_dusk_atmosphere(...)` line below.

## 4. Attach the race script

Select **race** → **Attach Script**. Set the path to `res://scripts/race.gd`. Replace the template with the full script below. Use consistent indentation throughout each file. If the editor uses tabs, convert the pasted spaces to tabs.

```gdscript
extends Node3D

const Menu = preload("res://scripts/ui/main_screen_hud.gd")
const Preview = preload("res://scripts/ui/main_screen_scene.gd")
const Catalog = preload("res://scripts/vehicles/vehicle_catalog.gd")
const Loader = preload("res://scripts/vehicles/vehicle_loader.gd")

@onready var anchor: Node3D = $car
@onready var camera: Camera3D = $car/ChaseCamera
@onready var display = $SpeedHUD/Display


func _ready() -> void:
    var key := GameSession.selected_circuit_key
    if key.is_empty():
        key = "fern_run"  # F6 without visiting the menu
    var vehicle_id := GameSession.selected_vehicle_id
    if vehicle_id == 0:
        vehicle_id = 69  # F6 default, Toyota Supra

    var track := load_track(key)
    if track == null:
        push_error("Cannot load circuit " + key)
        return
    Preview._apply_dusk_atmosphere(track, key)

    var grid := track.get_node_or_null("Racing/Grid")
    if grid == null or grid.get_child_count() == 0:
        push_error("Missing starting grid on " + key)
        return
    var slot := grid.get_child(0) as Node3D
    if slot == null:
        push_error("First grid slot must be a Node3D")
        return
    anchor.global_transform = slot.global_transform

    var model := load_car(vehicle_id)
    if model == null:
        push_error("Cannot load vehicle %d" % vehicle_id)
        return
    anchor.add_child(model)

    camera.position = Vector3(0, 2.2, 6.0)
    camera.look_at(anchor.to_global(Vector3(0, 0.9, -3)), anchor.global_basis.y)
    camera.make_current()

    display.bind_track(track)
    display.set_positions(anchor.global_transform)
    display.set_vehicle(0, 0, 0, 0, 0.0, 0.0)
    print("Race loaded ", key, " / ", model.name, " / ", slot.name)


func load_track(key: String) -> Node3D:
    for circuit in Menu.CIRCUITS:
        if circuit["key"] == key:
            var packed := load(circuit["scene"]) as PackedScene
            if packed == null:
                return null
            var track := packed.instantiate() as Node3D
            if track:
                $scene.add_child(track)
            return track
    return null


func load_car(vehicle_id: int) -> Node3D:
    for entry in Catalog.discover():
        if entry.catalog_id == vehicle_id:
            return Loader.create(entry)
    return null


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("ui_cancel"):
        get_viewport().set_input_as_handled()
        get_tree().change_scene_to_file("res://scenes/main_screen.tscn")
```

**Try F6 now** with race.tscn active. The defaults let you test Fern Run and car 69 before changing Drive. In the Scene dock, switch from **Local** to **Remote** while running. Expand **scene** to find the track and **car** to find Vehicle069 alongside ChaseCamera.

Three details matter here.

- The grid marker's full transform supplies position, direction and road banking. Copying only its position can point the car across the road.
- Local negative Z points forward. Positive Z puts the camera behind the car. Calling `make_current()` after loading the world takes over from its preview camera.
- [VehicleLoader](../scripts/vehicles/vehicle_loader.gd) applies the catalog's visual transform and rig. Loading a raw GLB would skip that setup. The model is still visual only.

## 5. Route Drive to race.tscn

Open [scripts/ui/main_screen_hud.gd](../scripts/ui/main_screen_hud.gd). Remove the now-unused `const SPEED_HUD = ...` line. Replace only `_launch_race()`, ending just before `_open_showroom()`.

```gdscript
func _launch_race() -> void:
    var track: Dictionary = CIRCUITS[_circuit_index]
    var entry = get_selected_vehicle()
    if not entry:
        push_error("Select a vehicle first")
        return
    GameSession.selected_vehicle_id = entry.catalog_id
    GameSession.selected_circuit_key = track["key"]
    race_started.emit(entry, track)
    if auto_switch_scenes:
        var error := get_tree().change_scene_to_file("res://scenes/race.tscn")
        if error != OK:
            push_error("Cannot open race.tscn " + error_string(error))
```

Keep the main screen as the project's startup scene. The menu now saves the selection and opens race.tscn. It should no longer instantiate a world or add a second HUD.

## 6. Check the complete flow

1. Press **F5**. Choose a car other than 69 and a circuit other than Fern Run. Press **Drive**. Compare the Output line with your picks. A different combination catches accidental use of F6 defaults.3
2. Confirm the car faces down the course, the camera is behind it, and the minimap shows the circuit and player arrow. Press **H** to cycle HUD modes.
3. Press **Esc**. Check that the menu remembers both selections. Change only the circuit, launch again, then change only the car. Repeat across the four circuits.
4. A stationary car at 0 km/h in neutral is expected. If the camera shows scenery, check that ChaseCamera is current. If the map is blank, check that bind_track receives the instantiated track, not the empty **scene** container. If the HUD appears twice, check the menu for the old HUD instantiation.

## 7. Extend the same scene later

First replace the stationary **car** anchor with a drivable vehicle scene. Keep the selected rig as its visual child, and feed actual physics values into `set_vehicle()` and `set_positions()` each physics tick. Get one player driving in practice before adding opponents.

Then move the circuit list and lighting helper out o1f the menu into shared scripts. Add a race configuration with a circuit key, environment preset, rules and a list of drivers. Give each driver a vehicle ID, controller type and unique grid slot. Validate capacity against the loaded grid before spawning.

| Mode | Who controls the vehicles | What changes |
|---|---|---|
| Practice | One local player | Optional lap timer and reset |
| Bots | Local player and AI drivers | Countdown, ordered checkpoints, standings and finish |
| Friends | Local input and networked participants | Host validates selections and assigns slots, synchronizes starts and decides results |

Keep one local chase camera and HUD per player viewport. Opponents should never take over the local camera. The same track and vehicle assets can serve all three modes.
