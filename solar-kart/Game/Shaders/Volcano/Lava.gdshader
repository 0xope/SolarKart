// All lava: lakes and rivers (one big quad), falls on the cliffs, streams on the
// volcano and the lava patches on the road. One small noise texture, read twice.
// UV2.x picks the kind: 0 lake (pattern lies in the world), 1 running down (UV in metres).
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

uniform sampler2D noise : repeat_enable, filter_nearest_mipmap;
uniform float pixel = 0.5;                       // metres per lava pixel
uniform float speed = 1.0;
uniform bool patch = false;                      // road hazard: UV 0..1 with a dark crust rim
uniform vec3 crust : source_color = vec3(0.22, 0.07, 0.07);
uniform vec3 ember : source_color = vec3(0.72, 0.13, 0.03);
uniform vec3 hot : source_color = vec3(1.0, 0.42, 0.04);
uniform vec3 core : source_color = vec3(1.0, 0.80, 0.20);

varying vec3 w;

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = floor(TIME * 8.0) / 8.0 * speed;   // steps, like a sprite animation
	float v;
	if (UV2.x > 0.5) {
		vec2 p = floor(UV / pixel) * pixel;
		float a = texture(noise, vec2(p.x / 26.0, p.y / 90.0 - t * 0.055)).r;
		float b = texture(noise, vec2(p.x / 15.0 + 0.3, p.y / 44.0 - t * 0.12)).g;
		v = a * 0.5 + b * 0.5 + 0.20;
	} else {
		vec2 p = floor(w.xz / pixel) * pixel;
		float a = texture(noise, p / 74.0 + vec2(t * 0.0060, t * 0.0026)).r;
		float b = texture(noise, p / 41.0 - vec2(t * 0.0052, t * 0.0085)).g;
		v = a * 0.60 + b * 0.40 + 0.13;
		v += 0.05 * sin(TIME * 0.9 + (w.x + w.z) * 0.03);         // slow breathing
		// the open sea far away is mostly cooled crust
		v -= smoothstep(260.0, 900.0, length(VERTEX)) * 0.30;
	}
	if (patch) {
		vec2 p = floor(w.xz / 0.4) * 0.4;
		v = texture(noise, p / 24.0 + vec2(t * 0.010, t * 0.004)).r * 0.6 + texture(noise, p / 14.0 - vec2(t * 0.008, t * 0.013)).g * 0.4 + 0.12;
		vec2 q = floor(UV * vec2(17.0, 26.0)) / vec2(17.0, 26.0);
		float rim = min(min(q.x, 0.96 - q.x) * 15.0, min(q.y, 0.96 - q.y) * 22.0);
		v = mix(0.12, v + 0.14, step(0.9 + 0.8 * texture(noise, q * 0.7).b, rim));
	}
	vec3 c = v < 0.30 ? crust : (v < 0.44 ? ember : (v < 0.70 ? hot : (v < 0.88 ? mix(hot, core, 0.55) : core)));
	ALBEDO = c;
}
