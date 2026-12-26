# Phase 6 effects and audio

Open a preview scene and press **F6**. The project startup scene stays unchanged. The three roadside previews show tire smoke on the left, sparks in the middle and dust on the right. Each effect is a separate scene instance. Toggle its visibility in the editor to isolate another effect.

| Scene | Capture | Draw calls in sampled frame |
|---|---|---:|
| [Day](../../scenes/effects/DayPreview.tscn) | [Daylight](Day.jpg) | 30 |
| [Rain](../../scenes/effects/RainPreview.tscn) | [Rain and fog](Rain.jpg) | 30 |
| [Night](../../scenes/effects/NightPreview.tscn) | [Moonlight and warm work light](Night.jpg) | 32 |
| [Water](../../scenes/effects/WaterPreview.tscn) | [Moving reflections](Water.jpg) | 2 |

The [coastal stage](../../scenes/effects/CoastalStage.tscn) batches 136 rocks, grass tufts and tree parts into four MultiMeshes. Day, rain and night each have a reusable Environment resource under `assets/effects`. The matching light direction, intensity and optional precipitation live in the preview scenes. These variants are opt-in. Weather and time of day remain fixed. The race scene uses the tire emitters independently of the previews.

## Motion

The existing [coast shader](../../assets/shaders/coast.gdshader) now drifts two normal samples in opposing directions. Set current_speed to zero for still water. This affects reflections only. The [breeze shader](../../assets/shaders/breeze.gdshader) bends grass using instance position and local height. The roots stay fixed. Sea and Olive use shaders. Fir uses a textured alpha cutout. Distant tree cards stay static.

The reusable GPU emitters run at 30 simulation steps per second, with shadows disabled. Their local spray direction is toward positive Z. The previews run continuously for inspection. The rain volume covers a fixed area around the camera.

| Emitter | Maximum particles | Lifetime in seconds |
|---|---:|---:|
| [Tire smoke](../../scenes/effects/TireSmoke.tscn) | 32 | 1.60 |
| [Dust](../../scenes/effects/Dust.tscn) | 26 | 1.35 |
| [Sparks](../../scenes/effects/Sparks.tscn) | 30 | 0.56 |
| [Rain](../../scenes/effects/Rain.tscn) | 1,050 | 0.85 |

## Sound

Use F6 on an individual audio scene to hear it immediately. Stop with F8. The [WAV](Preview.wav) and [MP3](Preview.mp3) sampler plays the following clips in order. The five preview streams live in `assets/effects/audio` alongside five additional race streams.

| Audio preview | Seconds | Playback |
|---|---:|---|
| [Engine rev](../../scenes/effects/audio/EngineRev.tscn) | 5.0 | Single rev |
| [Brake squeal](../../scenes/effects/audio/BrakeSqueal.tscn) | 2.4 | One shot |
| [Tire skid](../../scenes/effects/audio/TireSkid.tscn) | 3.0 | One shot |
| [Rolling tires](../../scenes/effects/audio/TireRoll.tscn) | 5.6 | Loop |
| [Coastal wind](../../scenes/effects/audio/CoastalWind.tscn) | 9.6 | Stereo loop |

Sound generated original effects for this project without external recordings or music. One-shots have short edge fades. The two loops crossfade their ends over 400 ms. The engine clip is a generic rev, with no RPM mapping. The sampler adds brief gaps and adjusts relative levels. Original WAVs and matching continuation files remain local under the ignored source_assets/effects/originals directory. The preview uses existing project geometry, original procedural effects and the [documented CC0 textures](../ASSET_ATTRIBUTION.md).

## Phase 3 race feedback

[Vehicle feedback](../../scripts/driving/vehicle_feedback.gd) belongs to the race scene. The car supplies speed, RPM, pedal inputs, rear contact points, gear changes and collision impulses. The [bus layout](../../default_bus_layout.tres) routes the three engine layers to Engine, tire and mechanical sounds to Effects, and wind to Ambience. All feed Master. The player uses one shared arcade sound set across the roster.

Sound produced the original 17-second vehicle recording and the earlier EngineRev source. The following edits use the original stereo WAVs, converted to mono 44.1 kHz Ogg Vorbis. The loops blend their tails into their heads with a raised cosine. The local source folder remains excluded from Git.

| Clip | Source and cut in seconds | Processing |
|---|---|---|
| Idle | Vehicle recording 1.00–5.60 | 0.82× speed, 220 ms overlap |
| Low | EngineRev 0.680–0.824 | 0.89× speed, 32 ms overlap |
| High | EngineRev 1.155–1.344 | 1.92× speed, 40 ms overlap |
| Shift | Vehicle recording 14.770–14.965 | 1.48× speed, short edge fades |
| Impact | Vehicle recording 14.730–16.300 | 0.76× speed, short edge fades |

RPM blends idle into low over 1,000–2,400 RPM and low into high over 3,200–5,700 RPM. Load sets engine gain. The shift cue plays when engaging a gear or changing between gears. Entering neutral stays silent. A 450 ms quiet interval separates impact sounds during a scrape. A normal impact speed of at least 7 m/s on a named hard structure can trigger sparks.

[Tire effects](../../scripts/driving/tire_effects.gd) reuse two smoke emitters, two dust emitters and one spark burst. Smoke and squeal require a rear tire on the circuit deck, over 10 km/h and at least 0.12 seconds above 3 m/s lateral speed. Sliding ends below 1.6 m/s. The race smoke lifetime is 0.68 seconds. The skid cue starts 0.83 seconds into TireSkid to skip its quiet lead-in. The 320-segment skid pool overwrites its oldest patches. Recovery clears the pool and all emitters. Dust requires a verified hit on Alpine’s Service/Scree mesh at over 12 km/h. Other ground stays dust-free until classified.

Running lamps use existing model profiles. Brake intensity changes only explicitly identified brake materials, leaving other surfaces and copies of the car untouched. The race scene never starts the showroom animation.

## Verification

After Godot has imported the assets, run from the project root.

```sh
godot --headless --script tests/effects.gd
godot --headless --script tests/vehicle_feedback.gd
mkdir -p /tmp/race-effects
FX_CAPTURE=/tmp/race-effects godot --resolution 1280x720 --fixed-fps 60 --script tests/effects.gd
```

The [test](../../tests/effects.gd) checks particle budgets and settings, audio length, loop flags and muted playback, and preview composition. With a renderer and an existing capture directory it saves two frames per scene. The captures above used Godot 4.7.2 Forward+ on Radeon Vega 8. Fixed stepping makes timing repeatable. The draw counts describe these previews only. Circuit frame rates and exported builds remain outside this check.
