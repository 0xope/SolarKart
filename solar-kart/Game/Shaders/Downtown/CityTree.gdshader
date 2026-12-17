// Street trees (instanced). UV2.x = how much a block moves: trunks 0, crowns a little.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D detail : repeat_enable, filter_nearest_mipmap;

void vertex() {
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
	float phase = dot(MODEL_MATRIX[3].xz, vec2(0.173, 0.119));
	VERTEX.x += sin(TIME * 1.1 + phase) * UV2.x * 0.16;
	VERTEX.z += sin(TIME * 0.9 + phase * 1.7) * UV2.x * 0.10;
}

void fragment() {
	vec3 d = texture(detail, UV).rgb - 0.5;
	ALBEDO = COLOR.rgb * (1.0 + (COLOR.a < 0.3 ? d.r : d.b) * 1.3);
	ROUGHNESS = 1.0;
}
