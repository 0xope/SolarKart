// Palms, bushes, flowers and banners: pixel-art cut-outs that sway in the wind.
// UV2.x = how much this vertex moves, UV2.y = its phase. Every plant also gets a
// phase from its own position, so no two trees move together.
shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_opaque;

uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;
uniform float wind = 1.0;
uniform float brightness = 1.0;

void vertex() {
	float phase = UV2.y * 6.283 + dot(MODEL_MATRIX[3].xz, vec2(0.173, 0.119));
	float gust = 0.75 + 0.25 * sin(TIME * 0.37 + phase * 0.3);
	float a = sin(TIME * 1.35 + phase) * gust;
	float b = sin(TIME * 2.2 + phase * 1.7) * gust;
	VERTEX.x += a * UV2.x * 0.42 * wind;
	VERTEX.z += b * UV2.x * 0.2 * wind;
	VERTEX.y += b * UV2.x * 0.16 * wind;
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	vec4 t = texture(atlas, UV);
	ALBEDO = t.rgb * COLOR.rgb * brightness;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
}
