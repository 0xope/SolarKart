// Waterfalls, streams and splash spray in one material.
// UV = metres, UV2.x = kind (0 falling, 0.5 stream, 1 spray), UV2.y = 0 top .. 1 bottom.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D flow : source_color, repeat_enable, filter_nearest_mipmap;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float kind = UV2.x;
	vec3 col;
	float alpha = 1.0;
	if (kind < 0.25) {
		float t = floor(TIME * 14.0) / 14.0;
		col = texture(flow, vec2(UV.x / 5.0, UV.y / 13.0 - t * 0.85)).rgb;
		float ragged = hash(vec2(floor(UV.x * 2.0), floor(t * 7.0)));
		col = mix(col, vec3(0.93, 0.98, 1.0), step(0.86 - ragged * 0.1, UV2.y) * 0.9);
		col = mix(col, vec3(0.93, 0.98, 1.0), step(UV2.y, 0.05) * 0.8);
	} else if (kind < 0.75) {
		float t = floor(TIME * 8.0) / 8.0;
		col = texture(flow, vec2(UV.x / 6.0, UV.y / 14.0 - t * 0.25)).rgb * vec3(0.5, 0.8, 0.98);
	} else {
		float t = floor(TIME * 9.0);
		vec2 c = floor(UV * 2.2);
		float n = hash(c + vec2(t * 1.7, floor(t * 0.5)));
		alpha = step(0.30 + 0.66 * (1.0 - UV2.y), n);
		col = mix(vec3(0.72, 0.9, 1.0), vec3(1.0), step(0.6, hash(c + 3.1)));
	}
	ALBEDO = col;
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
