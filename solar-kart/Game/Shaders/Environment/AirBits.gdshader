// Snowflakes (Ice Peak) and floating embers (Volcano Rush): square pixels in the air
// around the camera. Every bit has a fixed place in a box that repeats through the
// world, so they stay put while you drive past. All movement happens here: one mesh,
// one draw call, nothing to update per bit from a script.
//
// UV = place in the box (x, z), UV2.x = place in the box (y), UV2.y = layer
// (0 near, 1 middle, 2 far) + a random fraction. VERTEX = corner of the square.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec3 tint_a : source_color = vec3(1.0);
uniform vec3 tint_b : source_color = vec3(0.80, 0.91, 1.0);
uniform float fall = 3.2;                 // metres per second, negative = rises
uniform vec2 drift = vec2(0.0);           // metres travelled with the wind so far
uniform float gust : hint_range(0.0, 1.0) = 0.0;
uniform float density : hint_range(0.0, 1.0) = 1.0;
uniform float size = 1.0;
uniform float twinkle : hint_range(0.0, 1.0) = 0.0;

varying float alpha;
varying vec3 paint;

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

void vertex() {
	float layer = floor(UV2.y);
	float rnd = fract(UV2.y);
	float r2 = hash(rnd + UV.x);
	vec3 box = layer < 0.5 ? vec3(26.0, 16.0, 26.0) : (layer < 1.5 ? vec3(64.0, 34.0, 64.0) : vec3(170.0, 80.0, 170.0));
	float speed = fall * (layer < 0.5 ? 1.35 : (layer < 1.5 ? 1.0 : 0.85)) * (0.7 + 0.6 * rnd);
	vec3 p = vec3(UV.x, UV2.x, UV.y) * box;
	p.y -= TIME * speed;
	p.xz += drift * (0.7 + 0.6 * r2);
	p.x += sin(TIME * (0.7 + rnd) + r2 * 6.28) * 0.5;
	p.z += cos(TIME * (0.5 + r2) + rnd * 6.28) * 0.4;
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 q = mod(p - cam, box) - box * 0.5;
	q.y += box.y * 0.22;                                   // most of it above eye level, off the road
	float d = length(q);
	float s = size * (layer < 0.5 ? 0.085 : (layer < 1.5 ? 0.15 : 0.30)) * (0.7 + 0.7 * r2);
	// fade at the edge of the box, close to the lens and at the ground
	float keep = step(hash(UV.x * 7.1 + UV.y * 3.7), density) * step(0.05, cam.y + q.y);
	keep *= smoothstep(2.2, 4.5, d) * (1.0 - smoothstep(box.x * 0.38, box.x * 0.5, d));
	alpha = keep * (0.60 + 0.40 * r2) * (1.0 - twinkle * (0.5 + 0.5 * sin(TIME * (3.0 + 4.0 * rnd) + r2 * 6.28)));
	paint = mix(tint_a, tint_b, step(0.5, rnd));
	vec4 v = VIEW_MATRIX * vec4(cam + q, 1.0);
	// gusts stretch the squares a little, like streaks of blown snow
	v.xy += VERTEX.xy * s * vec2(1.0 + gust * 0.9, 1.0) * step(0.02, alpha);
	VERTEX = v.xyz;
}

void fragment() {
	ALBEDO = paint;
	ALPHA = alpha;
}
