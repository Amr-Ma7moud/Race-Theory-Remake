# Source register

All six sets are [Poly Haven CC0 assets](https://polyhaven.com/license). [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) permits commercial use and redistribution. No attribution or additional redistribution conditions are required for these assets. Credits below are voluntary.

Paths are relative to res://assets/textures/. Each JPG pattern denotes the three unchanged diffuse, OpenGL normal and roughness files with suffixes _diff.jpg, _nor_gl.jpg and _rough.jpg. Local filenames omit the size tag. Material tint and UV scale are applied in Godot.

|Asset|Creator|Files|Preparation|
|---|---|---|---|
|[Asphalt 02](https://polyhaven.com/a/asphalt_02)|Rob Tuytel|asphalt_02_*.jpg|2K road and darker wear|
|[Aerial Grass Rock](https://polyhaven.com/a/aerial_grass_rock)|Rob Tuytel|aerial_grass_rock_*.jpg|1K hillside|
|[Gravel Ground 01](https://polyhaven.com/a/gravel_ground_01)|Rob Tuytel|gravel_ground_01_*.jpg|1K shoulder and masonry|
|[Pine Bark](https://polyhaven.com/a/pine_bark)|Dimitrios Savva|pine_bark_*.jpg|1K trunks|
|[Rock Face 03](https://polyhaven.com/a/rock_face_03)|Dario Barresi and Rico Cilliers|rock_face_03_*.jpg|1K cuts and stone|
|[Fir Tree 01](https://polyhaven.com/a/fir_tree_01)|Rob Tuytel and Rico Cilliers|Fir.png|Combined 1K twig diffuse and alpha into RGBA for original foliage cards. No model included.|

All geometry and sign layouts were made for Race Theory. Sign lettering is rasterized from [DejaVu Sans Bold](https://dejavu-fonts.github.io/License.html). No font software is bundled.

Ridge.png is also derived from Fir Tree 01 by layering, rotating and tinting its twig cards into a distant tree silhouette. Swell.png is an original static wave normal map.

## Vehicles

The [roster](vehicles/ROSTER.md) records all selected listings. All 70 are included. Keep the roster with these credits. Each row gives the title, original uploader, Sketchfab source and local definition. The [source manifest](../source_assets/vehicles/manifest.json) also records the canonical links and Creative Commons Attribution 4.0 notices for the 68 Sketchfab GLBs. Those copies were converted to static poses, resized, aligned and grouped by material, with glass adjustments and textures reduced to at most 1024 pixels per side. The [profiles](../source_assets/vehicle_profiles.json) record finish adjustments including custom paint, window and wheel materials. Incompatible detail textures were omitted on #013, #079, #089, #091, #094, #095, #097 and #102. Some non-vehicle geometry was removed, including the Lotus backdrop and driver, an RX-7 ground plane, Porsche 918 collision and shadow geometry and Challenger light markers. The Porsche 918 file contains game-mod naming. Verify original rights before distribution.

The other two cars use creator-provided Blender archives. Martin Trafas linked the alternative source archives in his model descriptions. Both listings specify [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/). Retain the title, author, source, license link and change notice with distributed versions. No endorsement is implied. Manufacturer marks and other third-party rights have not been independently cleared.

### 066 · Datsun 280Z

[FREE] Datsun 280Z by Martin Trafas · [Sketchfab](https://sketchfab.com/3d-models/none-0789ab2ece9442de94b3c41595e0ecbd) · [Author's source archive](https://drive.google.com/file/d/1chprjNvGugNMYTvpXQnBKWKz6Lrl6ndD/view) · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

Local file `res://assets/vehicles/v066_datsun_280z/model.glb`. Converted the Blender model to glTF, simplified materials for direct PBR texture use, changed paint to orange, adjusted chrome, trim, glazing and lamp lenses, and capped maps at 1024 px. The vehicle definition applies a 1.2 scale, ground offset, centering and a 180° yaw. Approximate visual length 4.34 m.

### 075 · BMW M3 E30

[FREE] BMW M3 E30 by Martin Trafas · [Sketchfab](https://sketchfab.com/3d-models/none-ac3c7013434e403e8faff87948caf422) · [Author's source archive](https://drive.google.com/file/d/1Q90hgp1deq4El61YaqiDfI7eSyEpCtjE/view) · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

Local file `res://assets/vehicles/v075_bmw_m3_e30/model.glb`. Removed the source studio floor, converted the Blender mesh to glTF, simplified materials, changed paint to blue, adjusted glazing, lenses and rear light emission, and capped maps at 1024 px. The vehicle definition applies ground offset, centering and a 180° yaw. Approximate visual length 4.36 m.
