// Race track asphalt. The shine is faked: at a low angle the road picks up a little
// sky colour in broad pixel streaks. No reflection pass, no extra draw calls.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D tex : source_color, repeat_enable, filter_nearest_mipmap_anisotropic;
uniform vec3 sheen : source_color = vec3(0.46, 0.64, 0.92);
uniform float strength = 0.26;

void fragment() {
	vec2 uv = vec2(UV.x, (UV.y - 0.25) * 4.0);
	vec3 c = texture(tex, uv).rgb;
	float low = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float streak = texture(tex, vec2(UV.x * 0.13, uv.y * 0.9)).b;
	ALBEDO = mix(c, sheen, low * low * strength * smoothstep(0.06, 0.20, streak));
	ROUGHNESS = 1.0;
}
