// Blowing dust: pixel puffs on a few quads, far from the road. No particles.
// UV in metres, UV2.x = 1 at the dense foot .. 0 at the thin top, UV2.y = speed.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.70, 0.42);
uniform float amount : hint_range(0.0, 1.0) = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float t = floor(TIME * 10.0) / 10.0;
	vec2 p = vec2(UV.x - t * UV2.y, UV.y);
	float n = hash(floor(p / 0.9)) * 0.55 + hash(floor(p / 2.7) + 7.0) * 0.45;
	ALBEDO = tint * (0.86 + 0.2 * hash(floor(p / 1.8)));
	ALPHA = step(1.0 - UV2.x * 0.62 * amount, n);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
