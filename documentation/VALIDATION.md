# Validation record

Godot 4.7.2 stable on Linux. The offline pipeline used Python, NumPy, SciPy, Pillow and ImageMagick outside the resource tree. Blender was unavailable. No generator or runtime script is needed to open the world.

## Checks

- Imported meshes, texture sets and scenes with Godot. The first pass exposed malformed material decimals, corrected before rendering. Early sandboxed editor runs reported debugger socket errors. The final unrestricted import log is the reference.
- Checked every external resource path in the scene and material files. Ran the assembled scene with the headless engine and Vulkan Forward+.
- Compared all asphalt and shoulder OBJ quad corners against the corresponding concave collision triangles, including the wrap back to the first station. All adjacent section ends and lateral seams matched at exported precision. 18,704 triangles, no zero area faces. The shortest doubled triangle area was 2.90 square metres. Centreline length 4,676.11 m. Elevation range 26.15–152.57 m. Peak grade 11.96%.
- First rendered the 260 m benchmark near station 411. Revised sparse foliage, sampled tree bases against the terrain, cleared the gallery, corrected camera axes and replaced distant geometry.
- Static views use temporary scene copies with a single camera selected. Godot Movie Maker captured frames at the project resolution. The screenshots directory contains JPEG conversions of frame two, without colour edits. Overview uses less haze to reveal the layout.
- Road and shoulder collision only. The circuits have no controllers or gameplay code. The independent vehicle showroom uses GDScript for model loading and camera framing.

## Outstanding art and QA work

This is a first assembled environment. The nine views cannot certify every roadside contact or tunnel sightline. Inspect the route continuously before integrating vehicles. Check terrain clearance, wall ends, foundations and guardrail transitions, particularly around the switchbacks and gallery. The adjoining apron and turnout lack dedicated collision.

Tree variety is limited. Large rocks, the tunnel cap, cut slopes and distant ridges can read as faceted or repetitive. The garages and homes have simplified facades. Ground materials change at triangle boundaries. The road repeats a cracked surface and needs more local repairs, grime, and paint variation. Sea ripples are static. The lighting uses sky ambient and emissive strips without baked tunnel bounce. Dedicated broadleaf species, flowers, stumps, transit shelters, fuel pumps and a complete furniture and drainage pass remain outstanding.

Final import and nine capture logs contained no errors or warnings. Nine distinct 1920 × 1080 captures were visually inspected. Sunset is the default. Viaduct is the deck view and Riviera is the driver view.
