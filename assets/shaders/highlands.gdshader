shader_type spatial;
render_mode cull_disabled;

uniform sampler2D stone : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D variation : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color;
uniform vec3 accent : source_color;
uniform float frequency;
uniform float bedding;
varying vec3 position_ws;
varying vec3 weights;

void vertex() {
	position_ws = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = abs(MODEL_NORMAL_MATRIX * NORMAL);
	weights = n / max(n.x + n.y + n.z, 0.0001);
}

void fragment() {
	vec3 p = position_ws * frequency;
	vec3 x = texture(stone, p.zy).rgb;
	vec3 y = texture(stone, p.xz).rgb;
	vec3 z = texture(stone, p.xy).rgb;
	vec3 colour = x * weights.x + y * weights.y + z * weights.z;
	vec2 a = texture(relief, p.zy).rg - 0.5;
	vec2 b = texture(relief, p.xz).rg - 0.5;
	vec2 c = texture(relief, p.xy).rg - 0.5;
	vec3 detail = vec3(0.0,a.y,a.x) * weights.x + vec3(b.x,0.0,b.y) * weights.y + vec3(c,0.0) * weights.z;
	float mottling = texture(variation, (position_ws.xz + position_ws.y * 0.48) * 0.011).r;
	float far_slope = smoothstep(90.0, 440.0, length(VERTEX));
	// Suppress short repeats on the ridgeline and break up long planar cuts.
	float macro = texture(variation, position_ws.xz * 0.0017 + position_ws.y * 0.0009).r;
	mottling = mix(mottling, macro, 0.74 * far_slope);
	colour = mix(colour, textureLod(stone, p.xz, 9.0).rgb, 0.82 * far_slope);
	float height = position_ws.y * 1.75 + position_ws.x * 0.08 + 4.0 * mottling;
	float layers = sin(height) * 0.55 + sin(height * 0.27) * 0.45;
	vec3 grade = mix(tint, accent, smoothstep(0.28, 0.8, mottling));
	ALBEDO = colour * grade * (1.0 + bedding * layers * (1.0 - 0.92 * far_slope) + (macro - 0.5) * 0.4);
	ROUGHNESS = 0.87;
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * detail * 1.15);
}
