// Torch fire: stacked blocks that stretch and lick sideways.
// UV2.x = height in the flame (0 root .. 1 tip), UV2.y = phase of this torch.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

varying float tone;

void vertex() {
	float t = floor(TIME * 12.0) / 12.0;
	float p = UV2.y * 40.0;
	float lick = sin(t * 9.0 + p) * 0.5 + sin(t * 14.3 + p * 1.7) * 0.5;
	VERTEX.y += UV2.x * UV2.x * (0.55 + 0.45 * lick);
	VERTEX.x += UV2.x * 0.24 * sin(t * 7.1 + p + UV2.x * 3.0);
	VERTEX.z += UV2.x * 0.20 * cos(t * 6.3 + p * 1.3 + UV2.x * 2.0);
	tone = UV2.x + lick * 0.08;
}

void fragment() {
	ALBEDO = tone < 0.22 ? vec3(1.0, 0.90, 0.36) : (tone < 0.50 ? vec3(1.0, 0.56, 0.07) : (tone < 0.80 ? vec3(0.96, 0.24, 0.03) : vec3(0.62, 0.07, 0.03)));
}
