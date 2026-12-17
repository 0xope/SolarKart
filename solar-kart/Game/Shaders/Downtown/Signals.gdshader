// Traffic lights. UV2.x = which lamp (0 green, 1 amber, 2 red), UV2.y = when this
// junction starts its cycle. The colours change here, so no script runs for them.
shader_type spatial;
render_mode cull_back, unshaded;

void fragment() {
	float t = fract(TIME / 13.0 + UV2.y) * 13.0;
	float on = t < 5.5 ? 0.0 : (t < 7.0 ? 1.0 : 2.0);
	vec3 c = UV2.x < 0.5 ? vec3(0.05, 1.0, 0.25) : (UV2.x < 1.5 ? vec3(1.0, 0.55, 0.03) : vec3(1.0, 0.04, 0.04));
	ALBEDO = c * (abs(on - UV2.x) < 0.5 ? 1.0 : 0.10);
}
