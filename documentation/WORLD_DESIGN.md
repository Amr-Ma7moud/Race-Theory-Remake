# Porto Alto

One metre per unit, Y up. The fictional route starts on the southern shelf heading east (+X). The sea lies towards +Z. An inland ridge separates the northern gallery from a pair of western switchbacks.

|Distance along centreline|Landmark|
|---|---|
|0.08–0.37 km|Garage apron and staggered grid|
|0.57–0.75 km|Concrete viaduct across the inlet|
|0.79–1.05 km|Original benchmark bend and turnout|
|1.75–2.21 km|Eastern climbing esses|
|2.35–2.67 km|Vaulted mountain gallery|
|2.71 km|High point near 153 m|
|3.36–3.75 km|Western switchbacks|
|4.68 km|Return to the grid|

A periodic cubic centreline was resampled into 2,338 stations. Banking follows signed curvature up to 6% with a 1.2% crown on each half. The 12 m carriageway expands to 18 m at the grid and turnout. Shoulders add 1.8 m per side. Road and shoulder collision lives in Circuit/Deck. Keep the mesh and shape in sync when revising the alignment.

Landscape groups the sea and triangulated hillside surfaces. Crag, Spruce, Pine, Tuft and Crown contain instanced scenery. Gallery and Viaduct own the structures around the continuous pavement. Village, Utilities, Service, Striping and Rails contain the built detail. The original OBJ meshes use shared materials. The scenery layer adds static detail meshes without changing the road or environment collisions.

## Phase 03 · Scenery

Each world instances its own packed scene from `scenes/detail/`. The offline bake samples terrain through WorldCollision/Landscape, places roadside plant clusters, fits drainage grates along the shoulders and groups details into 160 m cells. Visibility ends at 255 m from each cell centre with an 18 m margin. These are decorative surfaces. The collision bake ignores Scenery.

Alpine also has window trim, vents, shutters and 18 warm, shadowless gallery lights that fade from 95 to 133 m. Saltwind gets sparse dry vegetation and warmer haze. Red Gorge has layered sandstone and blue-green rosettes. Fern Run uses darker foliage and pale blossoms.

The three shaders in `assets/shaders/` reuse the existing texture library. Asphalt uses the original six-metre UV repeats to place rubber tracks, repair patches and dusty edges. Highlands varies terrain colour, projects detail along three axes and reduces distant texture repetition. Coast combines two scales of the static sea normal map. Cloud cover and the noise field are generated offline.

### Rebuild

After importing the source meshes, run `godot --headless -s source_assets/bake_scenery.gd` from the project root. Rebuild changed collision geometry first if the road alignment or terrain changed. The generator expects the current deck layout, paired village window quads and Alpine gallery stations. Run `godot --headless -s tests/world_collision.gd` after changes. The scenery bake uses fixed seeds and needs no external downloads or add-ons.
