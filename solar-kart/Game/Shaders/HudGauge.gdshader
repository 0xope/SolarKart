// Lit parts of the speedometer: 24 speed segments on a half circle, a white marker
// at the current speed, and 10 slanted nitro cells. One quad, one draw call.
shader_type canvas_item;

uniform float speed : hint_range(0.0, 1.0) = 0.0;
uniform float nitro : hint_range(0.0, 1.0) = 1.0;
uniform float boost : hint_range(0.0, 1.0) = 0.0;

const vec2 SIZE = vec2(340.0, 270.0);
const vec2 CENTER = vec2(170.0, 165.0);

void fragment() {
	vec2 p = floor(UV * SIZE / 2.0) * 2.0 + 1.0;      // same 2 px grid as the frame art
	vec4 c = vec4(0.0);
	vec2 d = p - CENTER;
	float r = length(d);
	if (r > 112.0 && r < 148.0 && d.y < 0.0) {
		float a = 1.0 - atan(-d.y, d.x) / PI;          // 0 left .. 1 right
		float s = a * 24.0;
		float i = floor(s);
		float gap = step(0.10, fract(s)) * step(fract(s), 0.92);
		float lit = step(i + 0.5, speed * 24.0);
		vec3 on = mix(vec3(0.10, 0.86, 1.0), vec3(0.42, 0.97, 1.0), step(130.0, r));
		on = mix(on, vec3(1.0, 0.72, 0.14), step(18.0, i));      // amber in the red zone
		on = mix(on, vec3(1.0, 0.34, 0.22), step(21.0, i));
		vec3 off = vec3(0.17, 0.27, 0.46);
		c = vec4(mix(off, on, lit), gap * mix(0.62, 1.0, lit));
		float mark = step(abs(a - clamp(speed, 0.004, 0.996)), 0.008);
		c = mix(c, vec4(1.0), mark);
	}
	// nitro cells
	float y = p.y - 222.0;
	if (y >= 0.0 && y < 30.0) {
		float x = p.x - 22.0 - (30.0 - y) * 0.26;
		float w = 28.8;
		float i = floor(x / w);
		float f = x - i * w;
		if (i >= 0.0 && i < 10.0 && f < 24.0) {
			float lit = step(x / (w * 10.0), nitro);
			vec3 on = y < 8.0 ? vec3(0.62, 0.98, 1.0) : (y < 22.0 ? vec3(0.13, 0.84, 1.0) : vec3(0.04, 0.58, 0.92));
			on = mix(on, vec3(1.0, 0.86, 0.35), boost);
			c = mix(vec4(0.12, 0.22, 0.42, 0.85), vec4(on, 1.0), lit);
		}
	}
	COLOR = c;
}
