// Billboards, neon signs and road signs: one picture sheet, one material.
// UV2.y = number of adverts the screen cycles through (0 = UV points straight into the sheet)
// UV2.x = first advert (screens) or pulse phase (neon, 0 = steady)
shader_type spatial;
render_mode cull_back, unshaded;

uniform sampler2D sheet : source_color, filter_nearest_mipmap, repeat_disable;
uniform float hold = 6.0;                        // seconds per advert

vec2 cell(float i, vec2 uv) {
	i = mod(i, 8.0);
	uv = clamp(uv, vec2(0.004), vec2(0.996));
	return (vec2(mod(i, 2.0), floor(i * 0.5)) + uv) * vec2(0.5, 0.16666667);
}

void fragment() {
	vec2 uv = UV;
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	float glow = 1.0;
	if (UV2.y > 0.5) {
		dx *= vec2(0.5, 0.16666667);
		dy *= vec2(0.5, 0.16666667);
		float frames = floor(UV2.y + 0.5);
		float first = floor(UV2.x + 0.5);
		float t = TIME / hold + first * 0.37;
		float n = floor(t);
		float p = fract(t);
		// the next advert arrives as a wave of pixel blocks
		vec2 b = floor(UV * vec2(16.0, 8.0));
		float turn = (b.x + b.y) / 22.0;
		float done = step(turn, (p - 0.90) / 0.10);
		uv = cell(first + mod(n + done, frames), UV);
		glow = 1.0 + 0.5 * step(abs((p - 0.90) / 0.10 - turn), 0.07) * step(0.9, p) * step(1.5, frames);
	} else if (UV2.x > 0.0) {
		glow = 0.92 + 0.14 * sin(TIME * 2.2 + UV2.x * 6.283);
	}
	ALBEDO = textureGrad(sheet, uv, dx, dy).rgb * glow;
}
