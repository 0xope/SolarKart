// Makes the cloth of the existing checkered flag models wave. The pole side stays put.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D tex : source_color, filter_nearest_mipmap;
uniform float wind = 0.7;

void vertex() {
	float k = clamp(VERTEX.x + 0.5, 0.0, 1.0);                 // 0 at the pole
	VERTEX.z += sin(VERTEX.x * 7.0 - TIME * 4.2) * 0.10 * k * wind;
	VERTEX.y += sin(VERTEX.x * 4.0 - TIME * 3.1) * 0.035 * k * wind;
}

void fragment() {
	ALBEDO = texture(tex, UV).rgb;
	ROUGHNESS = 1.0;
}
