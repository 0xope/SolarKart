shader_type canvas_item;
// Cuts a picture into the same slanted shape as the race-mode cards:
// the left edge leans in at the top, the right edge leans in at the bottom.
// slant = how far the edges lean, as a part of the picture's width (0 = square).
uniform float slant : hint_range(0.0, 0.5) = 0.12;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float left = slant * (1.0 - UV.y);
	float right = 1.0 - slant * UV.y;
	float aa = fwidth(UV.x) * 1.5;
	c.a *= smoothstep(left, left + aa, UV.x) * (1.0 - smoothstep(right - aa, right, UV.x));
	COLOR = c;
}
