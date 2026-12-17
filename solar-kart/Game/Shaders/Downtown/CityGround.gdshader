// The whole city floor is one quad. `plan` is the painted street plan (1 pixel = 1 m,
// shadows included); its alpha says which pixel pattern goes on top.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D plan : source_color, filter_nearest_mipmap, repeat_disable;
uniform sampler2D detail : repeat_enable, filter_nearest_mipmap;
uniform vec4 area = vec4(-470.0, -230.0, 1070.0, 930.0);       // x, z, width, depth in metres
uniform vec3 beyond : source_color = vec3(0.50, 0.56, 0.68);

varying vec2 w;

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 q = (w - area.xy) / area.zw;
	vec4 c = texture(plan, q);
	vec3 d = texture(detail, w / 8.0).rgb - 0.5;
	float k = c.a < 0.6 ? d.g * 0.95 : (c.a < 0.85 ? d.b : d.r * 0.8);
	vec2 e = step(vec2(0.0), q) * step(q, vec2(1.0));
	ALBEDO = mix(beyond, c.rgb * (1.0 + k), e.x * e.y);
	ROUGHNESS = 1.0;
}
