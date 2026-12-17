// Every solid block of the Tropical Ring island (terrain, cliffs, huts, fences, gantry).
// Vertex colour = paint. Vertex alpha picks the pixel pattern:
// 0 grass, 0.33 rock, 0.66 sand / wood, 1 plain. One material = very few draw calls.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D detail : repeat_enable, filter_nearest_mipmap;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.62;

void vertex() {
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	vec3 d = texture(detail, UV).rgb - 0.5;
	float a = COLOR.a;
	float k = a < 0.17 ? d.r : (a < 0.5 ? d.g : (a < 0.83 ? d.b : 0.0));
	ALBEDO = COLOR.rgb * (1.0 + k * detail_strength * 2.0);
	ROUGHNESS = 1.0;
}
