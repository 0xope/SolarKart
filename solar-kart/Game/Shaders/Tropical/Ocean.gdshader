// Pixel ocean. A small "distance to shore" map gives shallow turquoise water near
// every beach and deep blue offshore. Crests are two scrolling pixel tiles that
// move in steps (like sprite animation). No reflections, no transparency: cheap.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;

uniform sampler2D waves : repeat_enable, filter_nearest_mipmap;
uniform sampler2D shore_map : repeat_disable, filter_linear;
uniform vec4 shore_rect;   // x, z, size, size (world metres)
uniform vec3 foam : source_color = vec3(0.93, 0.99, 1.0);
uniform vec3 shallow : source_color = vec3(0.30, 0.86, 0.86);
uniform vec3 mid : source_color = vec3(0.07, 0.58, 0.90);
uniform vec3 deep : source_color = vec3(0.03, 0.36, 0.80);
uniform vec3 horizon : source_color = vec3(0.42, 0.74, 0.97);
uniform vec3 glint : source_color = vec3(0.62, 0.92, 1.0);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = wpos.xz;
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	vec2 cell = (floor(w) + 0.5);                    // 1 m water pixels
	vec2 suv = (cell - shore_rect.xy) / shore_rect.zw;
	float shore = texture(shore_map, clamp(suv, 0.0, 1.0)).r * 64.0;   // metres
	vec2 off = step(abs(suv - 0.5), vec2(0.497));
	shore = mix(64.0, shore, off.x * off.y);          // open sea outside the map
	float step_t = floor(TIME * 7.0) / 7.0;

	vec2 a_uv = w / 46.0 + vec2(step_t * 0.016, step_t * 0.007);
	vec2 b_uv = w.yx / 71.0 + vec2(-step_t * 0.009, step_t * 0.012);
	vec3 a = texture(waves, a_uv).rgb;
	vec3 b = texture(waves, b_uv).rgb;
	float swell = (a.g + b.g) - 1.0;                  // soft patches

	// Banded depth colour, edges broken up by the swell.
	float s = shore + swell * 9.0;
	vec3 col = mix(shallow, mid, smoothstep(4.0, 22.0, floor(s / 3.0) * 3.0));
	col = mix(col, deep, smoothstep(20.0, 62.0, floor(s / 5.0) * 5.0));
	col *= 1.0 + swell * 0.16;

	// Crests and glints, fading out with distance so the horizon stays calm.
	float near = 1.0 - smoothstep(120.0, 620.0, dist);
	float crest = step(0.75, a.r) * 0.75 + step(0.75, b.r) * 0.4;
	col = mix(col, glint, clamp(crest, 0.0, 1.0) * mix(0.12, 0.62, near));

	// Surf: a foam line that breathes in and out along every shore.
	float breathe = sin(step_t * 1.1 + (cell.x + cell.y) * 0.045) * 1.1;
	float line1 = step(shore + (a.g - 0.5) * 3.0, 2.9 + breathe);
	float line2 = step(abs(shore - 7.5 - breathe * 1.6 + (b.g - 0.5) * 5.0), 0.55);
	col = mix(col, foam, clamp(line1 * 0.92 + line2 * 0.5, 0.0, 1.0));

	ALBEDO = mix(col, horizon, smoothstep(350.0, 2100.0, dist) * 0.9);
}
