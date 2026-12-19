shader_type spatial;
// Cosmetic trail ribbon (CosmeticTrail.gd). The ribbon mesh is rebuilt every frame:
// UV.x = age along the trail (0 = at the kart, 1 = the tail end), UV.y = across (0..1),
// COLOR = the trail's colour for that point (alpha already faded with age).
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;

// 0 flow, 1 flame, 2 shimmer, 3 electric, 4 dashed, 5 wave
uniform int pattern = 0;
uniform float intensity = 1.0;
uniform float speed = 1.0;
uniform float core = 0.65;          // white-hot centre line

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float age = UV.x;
	float across = UV.y * 2.0 - 1.0;
	float edge = 1.0 - pow(abs(across), 2.5);
	float centre = pow(max(0.0, 1.0 - abs(across)), 5.0);
	float t = TIME * speed;
	float pat = 1.0;
	if (pattern == 0) {
		pat = 0.82 + 0.25 * sin(age * 22.0 - t * 9.0);
	} else if (pattern == 1) {
		float n = noise(vec2(age * 9.0 - t * 7.0, across * 2.5 + t));
		pat = 0.45 + 1.0 * n;
		edge *= smoothstep(0.0, 0.5, n + 0.35 - abs(across) * 0.4);
	} else if (pattern == 2) {
		float tw = step(0.9, hash(floor(vec2(age * 70.0 - t * 24.0, across * 5.0))));
		pat = 0.75 + tw * 1.4;
	} else if (pattern == 3) {
		float n = noise(vec2(age * 14.0 - t * 10.0, t * 3.0));
		float bolt = 1.0 - smoothstep(0.0, 0.18, abs(across - (n * 2.0 - 1.0) * 0.6));
		pat = 0.55 + bolt * 1.6;
	} else if (pattern == 4) {
		pat = 0.4 + 0.9 * step(0.45, fract(age * 14.0 - t * 4.0));
	} else {
		pat = 0.8 + 0.35 * sin(age * 30.0 - t * 12.0 + across * 2.0);
	}
	// premultiplied: the body covers the road (alpha) and also adds light on top,
	// so the colours stay vivid on bright tracks
	float a = clamp(COLOR.a * edge * pat, 0.0, 1.0);
	vec3 col = COLOR.rgb * (0.85 + 0.25 * pat) + vec3(centre * core * 0.45 * (1.0 - age));
	ALBEDO = col * intensity * a;
	ALPHA = a;
}
