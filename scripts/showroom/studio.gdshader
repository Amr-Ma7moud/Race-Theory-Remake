shader_type spatial;
render_mode cull_disabled;
uniform bool wall = false;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float band(float distance_to_line, float width) {
	float aa = max(fwidth(distance_to_line), 0.0001);
	return 1.0 - smoothstep(width - aa * 0.5, width + aa * 0.5, abs(distance_to_line));
}

void fragment() {
	float radius = length(world.xz);
	float angle = atan(world.x, world.z);
	vec3 gold = vec3(1.0, 0.46, 0.085);
	if (wall) {
		float height = world.y;
		float bay = angle * 12.0 / PI;
		float seam = abs(fract(bay) - 0.5);
		float bar = abs(fract(bay / 3.0 + 0.025 * height) - 0.5);
		float panel = smoothstep(0.0, 0.5, seam);
		vec3 steel = vec3(0.012, 0.022, 0.04) * (0.4 + panel * 0.6);
		steel *= 1.0 - 0.75 * band(seam, 0.003);
		float strip = band(bar, 0.009) * smoothstep(0.4, 0.7, height);
		float wash = exp(-bar * 20.0) + exp(-height * 0.9);
		ALBEDO = vec3(0.0);
		EMISSION = steel + vec3(0.51, 0.72, 1.0) * (strip * 2.0 + wash * 0.065);
		EMISSION += gold * (band(height - 0.19, 0.016) + 0.08 * exp(-abs(height - 0.19) * 6.0));
	} else {
		float stage = 1.0 - smoothstep(3.7, 3.73, radius);
		float joint = band(radius - 3.71, 0.025) + band(radius - 3.56, 0.008);
		float arc = step(0.45, cos(angle * 4.0)) * band(radius - 3.63, 0.012);
		ALBEDO = mix(vec3(0.004, 0.007, 0.012), vec3(0.021, 0.028, 0.038), stage) * (1.0 - joint * 0.75);
		ROUGHNESS = 0.43;
		SPECULAR = 0.16;
		METALLIC = 0.12;
		EMISSION = gold * arc + vec3(0.12, 0.17, 0.21) * band(radius - 3.8, 0.006);
	}
}
