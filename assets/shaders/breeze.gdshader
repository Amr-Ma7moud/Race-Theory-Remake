shader_type spatial;
render_mode cull_disabled;

uniform sampler2D foliage : source_color, hint_default_white, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.21, 0.31, 0.13);
uniform float bend : hint_range(0.0, 0.35) = 0.15;

void vertex() {
	// The grass and pine meshes have roots at local y=0 and tips near y=1.
	// Derive phase from the MultiMesh instance, keeping adjacent plants in sync.
	vec2 origin = MODEL_MATRIX[3].xz;
	float phase = dot(origin, vec2(0.29, 0.17));
	float gust = sin(phase - TIME * 2.1) + 0.32 * sin(1.83 * phase - TIME * 4.7);
	float height = clamp(VERTEX.y, 0.0, 1.0);
	vec3 wind = transpose(mat3(MODEL_MATRIX)) * vec3(0.89, 0.0, 0.46);
	VERTEX.xz += normalize(wind.xz) * height * height * bend * gust;
}

void fragment() {
	vec4 leaf = texture(foliage, UV);
	ALBEDO = leaf.rgb * tint;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.38;
	ROUGHNESS = 1.0;
}
