// Ice Peak's racing surface. Same texture and tiling as before; on top of it:
//  - pale streaks that stand under the sky and slide as you steer, like a frosted mirror
//  - broad patches of sky light that wander slowly and only show at a low angle
//  - a few tiny sparkles, never right in front of the kart
// No reflections are rendered. Road markings are separate pieces and stay untouched.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D tex : source_color, repeat_enable, filter_nearest_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 sheen : source_color = vec3(0.66, 0.88, 1.0);
uniform float shine : hint_range(0.0, 1.0) = 0.42;
uniform float gloss : hint_range(0.0, 1.0) = 0.6;
uniform float sparkle : hint_range(0.0, 1.0) = 1.0;

varying vec3 w;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = texture(tex, UV).rgb * tint;
	float low = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec2 p = floor(w.xz * 1.25) / 1.25;                         // 0.8 m pixels
	float a = sin(p.x * 0.21 + p.y * 0.13 + TIME * 0.30) + sin(p.y * 0.27 - p.x * 0.09 - TIME * 0.22) + 0.7 * hash(floor(p / 1.6));
	float patch_ = step(0.95, a) * 0.55 + step(1.65, a) * 0.45;
	c = mix(c, sheen, patch_ * low * low * shine);
	if (gloss > 0.0) {
		// what a mirror would show lies in the direction of view; bright and dark columns stand in for it
		vec3 cam = CAMERA_POSITION_WORLD;
		float along = atan(p.x - cam.x, p.y - cam.z);
		float s1 = hash(vec2(floor(along * 26.0), 3.0));
		float s2 = hash(vec2(floor(along * 61.0), 8.0));
		float flake = hash(floor(w.xz * vec2(1.6, 1.6)) + 17.0);              // frost breaks the streaks up
		float dist = length(w.xz - cam.xz);
		float bright = step(0.62, s1) * 0.65 + step(0.74, s2) * 0.35 * smoothstep(10.0, 24.0, dist);
		float fade = smoothstep(5.0, 13.0, dist) * (1.0 - smoothstep(90.0, 160.0, dist));
		c = mix(c, sheen, bright * step(0.34, flake) * fade * (0.45 + 0.55 * low) * gloss);
		c = mix(c, sheen, low * low * 0.36 * gloss);                     // sky glow towards the horizon
	}
	if (sparkle > 0.0) {
		float d = length(w - CAMERA_POSITION_WORLD);
		vec2 cell = floor(w.xz * 3.0);                          // 33 cm pixels
		float h = hash(cell);
		float t = fract(TIME * 0.21 + h * 173.0);
		float on = step(0.9925, h) * step(abs(t - 0.5), 0.030);
		on *= smoothstep(12.0, 18.0, d) * (1.0 - smoothstep(55.0, 80.0, d));
		EMISSION = vec3(0.85, 0.97, 1.0) * on * sparkle;
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
