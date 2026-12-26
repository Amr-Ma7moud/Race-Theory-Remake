shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_lambert_wrap, specular_disabled;

uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color;
uniform float opacity : hint_range(0, 1);
varying float age;
varying vec2 offset;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	offset = MODEL_MATRIX[3].xz * 0.23;
	float angle = INSTANCE_CUSTOM.x;
	float c = cos(angle);
	float s = sin(angle);
	VERTEX.xy = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy;
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = mat4(vec4(size, 0., 0., 0.), vec4(0., size, 0., 0.),
		vec4(0., 0., size, 0.), MODELVIEW_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float eddies = texture(turbulence, UV * 0.72 + offset).r;
	float edge = 1.0 - smoothstep(0.02, 1.0, dot(p, p) + 0.4 * (0.5 - eddies));
	float life = smoothstep(0., 0.12, age) * (1.0 - smoothstep(0.25, 1., age));
	ALBEDO = tint * (0.68 + 0.64 * eddies);
	ALPHA = edge * opacity * life * smoothstep(0.05, 0.66, eddies);
}
