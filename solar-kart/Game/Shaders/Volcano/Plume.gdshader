// Smoke columns and the crater's ember fountain: blocks that rise, grow and vanish.
// VERTEX = corner of a unit block, UV2.x = its place in the cycle, UV2.y = 0 smoke, 1 ember.
// COLOR.r = random. Opaque on purpose: no sorting and no see-through layers to pay for.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

uniform float height = 190.0;
uniform float width = 26.0;                      // size of a full-grown puff
uniform float cycle = 26.0;                      // seconds from birth to the top
uniform vec2 lean = vec2(0.55, 0.16);            // how far the wind carries it, x height
uniform float spread = 10.0;
uniform vec3 young : source_color = vec3(0.86, 0.30, 0.16);
uniform vec3 old : source_color = vec3(0.15, 0.09, 0.14);

varying vec3 paint;

void vertex() {
	float r = COLOR.r;
	float a = r * 43.0;
	vec3 o;
	float s;
	if (UV2.y < 0.5) {
		float t = fract(TIME / cycle + UV2.x);
		o = vec3(cos(a) * spread * (0.4 + t * 1.6) + lean.x * height * t * t, height * t, sin(a) * spread * (0.4 + t * 1.6) + lean.y * height * t * t);
		s = width * (0.40 + 1.25 * t) * (0.7 + 0.5 * r) * (1.0 - smoothstep(0.80, 1.0, t)) * smoothstep(0.0, 0.05, t);
		paint = mix(young, old, smoothstep(0.0, 0.34, t + r * 0.1));
	} else {
		float life = 2.6 + r * 1.6;
		float t = fract(TIME / life + UV2.x);
		float burst = 0.55 + 0.45 * sin(TIME * 0.7 + UV2.x * 2.0);      // the fountain swells and sinks
		float k = t * life;
		o = vec3(cos(a), 0.0, sin(a)) * spread * (0.3 + k * 0.9 * fract(r * 7.0)) + vec3(0.0, (height * 0.55 * burst + 16.0) * (t * 2.2 - t * t * 2.4), 0.0);
		s = width * 0.30 * (0.6 + 0.8 * r) * (1.0 - t * 0.7);
		paint = mix(vec3(1.0, 0.72, 0.16), vec3(0.95, 0.20, 0.03), t);
	}
	paint *= 0.80 + 0.20 * NORMAL.y + 0.06 * NORMAL.x;
	VERTEX = o + VERTEX * s;
}

void fragment() {
	ALBEDO = paint;
}
