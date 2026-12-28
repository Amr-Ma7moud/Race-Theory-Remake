shader_type spatial;
render_mode cull_disabled, specular_disabled;

// Retain the road's six-metre mapping and wear pattern.
uniform sampler2D asphalt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D variation : filter_linear_mipmap, repeat_enable;

void fragment() {
	float weather = texture(variation, UV * vec2(0.27, 0.078)).r;
	float lane = abs(abs(UV.x * 6.0) - 2.65);
	float rubber = 1.0 - smoothstep(0.085, 0.23, abs(lane - 0.79));
	vec3 base = texture(asphalt, UV).rgb * vec3(0.60, 0.68, 0.76);
	ALBEDO = base * (0.77 + weather * 0.46) * (1.0 - rubber * smoothstep(0.42, 0.71, weather) * 0.33);
	ROUGHNESS = 0.85;
}
