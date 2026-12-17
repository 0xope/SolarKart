// Fountain water: solid pixel blocks with foam running along them.
// UV = metres, UV2.x = kind (0 pool, 1 jet or falling sheet).
shader_type spatial;
render_mode cull_back, unshaded;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float t = floor(TIME * 10.0) / 10.0;
	vec3 c;
	if (UV2.x < 0.5) {
		vec2 q = floor(UV * 2.0 + vec2(sin(t * 0.8 + UV.y), cos(t * 0.6 + UV.x)) * 0.8);
		float n = hash(q + floor(t * 2.0) * 0.01);
		c = mix(vec3(0.03, 0.42, 0.78), vec3(0.16, 0.72, 0.95), step(0.55, n));
		c = mix(c, vec3(0.75, 0.96, 1.0), step(0.90, n));
	} else {
		float n = hash(floor(vec2(UV.x * 2.5, UV.y * 1.6 - t * 5.0)));
		c = mix(vec3(0.22, 0.70, 0.98), vec3(0.62, 0.92, 1.0), step(0.35, n));
		c = mix(c, vec3(1.0), step(0.75, n));
	}
	ALBEDO = c;
}
