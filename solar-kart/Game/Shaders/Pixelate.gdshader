// Pixelate.gdshader — "AAA pixel" post-process for Solar Kart.
// Renders the 3D frame on a low-res pixel grid, adds dark pixel outlines on
// edges, ordered (Bayer) dithering and a limited palette. One full-screen pass.
// Put on a full-screen ColorRect on a CanvasLayer BELOW the HUD.
shader_type canvas_item;
render_mode unshaded;

uniform float target_width = 427.0;
uniform float target_height = 240.0;
uniform float color_levels : hint_range(4.0, 64.0) = 20.0;
uniform float saturation : hint_range(0.5, 2.0) = 1.18;
uniform float contrast : hint_range(0.5, 2.0) = 1.08;
uniform float dither_strength : hint_range(0.0, 2.0) = 0.6;
uniform float outline_threshold : hint_range(0.0, 1.0) = 0.16;
uniform float outline_strength : hint_range(0.0, 1.0) = 0.38;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_nearest;

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

vec3 grab(vec2 cell, vec2 res) {
	return texture(screen_tex, (cell + 0.5) / res).rgb;
}

void fragment() {
	vec2 res = vec2(target_width, target_height);
	vec2 cell = floor(SCREEN_UV * res);
	vec3 col = grab(cell, res);

	// Pixel outline: darken a pixel when a neighbour is clearly brighter,
	// giving 1-pixel dark edges like hand-drawn sprites.
	float l = luma(col);
	float e = luma(grab(cell + vec2(1.0, 0.0), res)) - l;
	e = max(e, luma(grab(cell - vec2(1.0, 0.0), res)) - l);
	e = max(e, luma(grab(cell + vec2(0.0, 1.0), res)) - l);
	e = max(e, luma(grab(cell - vec2(0.0, 1.0), res)) - l);
	col = mix(col, col * (1.0 - outline_strength), step(outline_threshold, e));

	// Contrast + saturation for the punchy arcade palette.
	col = clamp((col - 0.5) * contrast + 0.5, 0.0, 1.0);
	float g = luma(col);
	col = clamp(mix(vec3(g), col, saturation), 0.0, 1.0);

	// Ordered dithering, then posterize to a limited palette.
	int idx = int(mod(cell.x, 4.0)) + int(mod(cell.y, 4.0)) * 4;
	col += (BAYER[idx] / 16.0 - 0.5) * dither_strength / color_levels;
	col = floor(clamp(col, 0.0, 1.0) * color_levels + 0.5) / color_levels;

	COLOR = vec4(col, 1.0);
}
