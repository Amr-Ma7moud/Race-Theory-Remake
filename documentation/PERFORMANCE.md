# Desktop performance

The 60 FPS goal remains unverified on a mid-range discrete GPU and was missed on the local integrated GPU.

Godot 4.7.2 stable, Vulkan 1.4.363 Forward+, AMD Radeon Vega 8 Graphics (RADV RAVEN), 1920 × 1080 project settings. The main scene opened on Sunset. A 150-frame run with VSync disabled and the dummy audio driver printed 16, 15, 15, 16, 14, 12, 13 and 15 FPS. These are short stationary samples. The earlier 11–13 FPS sample used Riviera and a different forest configuration, so the difference cannot be attributed to optimization alone. Movie recording timings are excluded.

The renderer uses 2× MSAA, SSAO, ACES, sky ambient, distance fog and a 4096 directional shadow atlas with a 210 m range. No SDFGI, SSIL, local probes, lightmaps, glow, SSR or volumetric fog. The sea uses sky reflections and a static normal field. Extra passes would need a separate cost and lighting review.

Shared materials, mipmaps, compressed textures, OBJ import LOD generation and 250 m MultiMesh cells limit work. Distant trees use crossed cards without shadows. Low plants have a 370 m cutoff. The road and landscape still span large bounds. Profile those meshes and foliage overdraw on target hardware before deciding how finely to subdivide them.

Repeat from the project directory with `godot --audio-driver Dummy --disable-vsync --quit-after 150 --print-fps`.
