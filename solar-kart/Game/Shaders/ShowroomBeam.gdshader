shader_type spatial;
// Showroom light beam over the garage / shop turntable: a see-through glowing
// cylinder, bright at the floor and at its edges, with slow rising bands.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.2, 0.8, 1.0, 1.0);
uniform float strength = 0.55;
uniform float band_speed = 0.6;

void fragment() {
	float up = clamp(UV.y, 0.0, 1.0);              // 0 = top, 1 = floor
	float fade = up * up;
	float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	float bands = 0.75 + 0.25 * sin(up * 26.0 + TIME * band_speed * 6.2832);
	ALBEDO = tint.rgb * fade * (0.12 + rim * rim * 0.9) * bands * strength;
}
