shader_type spatial;
render_mode cull_disabled;

uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D variation : filter_linear_mipmap, repeat_enable;

void fragment() {
	// Original road UVs measure six metres per repeat, centred on the crown.
	vec2 p = UV * 6.0;
	float grit = texture(variation, UV * 0.84).r;
	float weather = texture(variation, UV * vec2(0.27, 0.078)).r;
	float verge = smoothstep(3.8, 6.1, abs(p.x) + grit * 0.85);
	float path = abs(p.x) - 2.65 + 0.38 * sin(p.y * 0.044) + 0.1 * (weather - 0.5);
	float rubber = 1.0 - smoothstep(0.085, 0.23, abs(abs(path) - 0.79));
	rubber *= smoothstep(0.42, 0.71, weather) * (0.8 + grit * 0.4);

	// Vary the size, side and position of saw-cut asphalt repairs.
	float block = floor(p.y / 41.0);
	vec3 seed = fract(sin(block * vec3(12.7, 73.1, 4.2)) * 3141.59);
	vec2 offset = vec2(p.x - 7.6 * (seed.x - 0.5), mod(p.y, 41.0) - 7.0 - seed.y * 25.0);
	vec2 edge = abs(offset) - vec2(0.55 + seed.y, 1.1 + seed.z * 2.2);
	float repair = (1.0 - smoothstep(-0.04, 0.04, max(edge.x, edge.y) + (grit - 0.5) * 0.13)) * step(0.38, seed.z);
	float close = 1.0 - smoothstep(48.0, 130.0, length(VERTEX));
	vec3 base = texture(asphalt, UV).rgb * vec3(0.60, 0.68, 0.76);
	base *= 0.77 + 0.46 * weather;
	base *= 1.0 - close * (0.42 * rubber + 0.28 * repair);
	ALBEDO = mix(base, vec3(0.26, 0.18, 0.104), verge * grit * 0.32);
	ROUGHNESS = clamp(texture(roughness_map, UV).r - 0.13 * rubber + 0.06 * repair, 0.45, 1.0);
	NORMAL_MAP = texture(grain, UV).rgb;
	NORMAL_MAP_DEPTH = 0.72 - 0.24 * repair;
}
