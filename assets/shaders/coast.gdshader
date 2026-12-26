shader_type spatial;
render_mode cull_disabled;

uniform sampler2D swell : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D variation : filter_linear_mipmap, repeat_enable;

// Integer repeats over Godot's default 3600 second TIME rollover.
uniform float current_speed : hint_range(0.0, 2.0) = 1.0;

void fragment() {
	vec2 sea = UV * 340.0;
	vec2 drift = vec2(94.0, 41.0) * (TIME / 3600.0) * current_speed;
	vec2 small = texture(swell, sea * vec2(2.7, 4.3) + drift).xy;
	vec2 large = texture(swell, sea.yx * vec2(0.56, 0.91) - drift.yx).yx;
	float depth = texture(variation, sea * 0.048).r;
	depth = mix(depth, texture(variation, sea.yx * 0.013).r, 0.55);
	ALBEDO = mix(vec3(0.005, 0.045, 0.091), vec3(0.008, 0.155, 0.195), smoothstep(0.22, 0.78, depth));
	NORMAL_MAP = vec3(mix(large, small, 0.42), 1.0);
	NORMAL_MAP_DEPTH = 0.58;
	METALLIC = 0.24;
	ROUGHNESS = 0.12 + 0.15 * depth;
}
