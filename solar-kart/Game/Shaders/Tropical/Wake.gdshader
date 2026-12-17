// Foam behind a boat: pixel flecks that stream aft, spread out and thin away.
// UV.x = -1..1 across, UV.y = 0 at the hull .. 1 at the end. UV2.x = length in metres.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform float speed = 5.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float len = UV2.x;
	float t = floor(TIME * 12.0) / 12.0;
	float aft = UV.y * len;
	vec2 cell = vec2(floor(UV.x * 9.0), floor((aft - t * speed) / 0.8));
	float n = hash(cell);
	float arm = smoothstep(0.42, 0.95, abs(UV.x));                 // the two arms of the V
	float churn = (1.0 - smoothstep(0.0, 0.55, UV.y)) * (1.0 - smoothstep(0.15, 0.45, abs(UV.x)));
	float body = max(arm * 0.85, churn);
	float density = body * (1.0 - UV.y) * 1.25;
	ALBEDO = mix(vec3(0.55, 0.86, 1.0), vec3(1.0), step(0.45, density));
	ALPHA = step(n, density);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
