shader_type spatial;
// Neon underglow pool on the road under a kart (KartStyler.make_glow).
// A rounded-rectangle pool of light with a brighter rim, plus a motion per style:
//   0 breathe, 1 rainbow chase, 2 scanner sweep, 3 gold shimmer
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.13, 0.9, 1.0, 1.0);
uniform int mode = 0;
uniform float energy = 1.4;

vec3 hue(float h) {
	return clamp(abs(fract(h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 q = abs(p) - vec2(0.42, 0.62);
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	float pool = exp(-max(d, 0.0) * 6.0) * (0.55 + 0.45 * smoothstep(0.2, -0.3, d));
	float rim = exp(-abs(d) * 22.0) * 0.8;
	float a = pool + rim;
	vec3 c = tint.rgb;
	float breathe = 0.82 + 0.18 * sin(TIME * 2.2);
	if (mode == 1) {
		c = hue(atan(p.y, p.x) / 6.2832 + TIME * 0.35);
		breathe = 1.0;
	} else if (mode == 2) {
		float s = exp(-pow((p.y - sin(TIME * 2.4) * 0.8) * 5.0, 2.0));
		a += s * pool * 1.2;
	} else if (mode == 3) {
		vec2 cell = floor(UV * 26.0);
		float tw = step(0.86, hash(cell)) * (0.5 + 0.5 * sin(TIME * 5.0 + hash(cell + 3.1) * 40.0));
		a += tw * pool * 1.5;
		c = mix(c, vec3(1.0, 0.97, 0.85), tw * 0.6);
	}
	ALBEDO = c * a * energy * breathe;
}
