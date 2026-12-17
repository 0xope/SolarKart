// Pixel surface for the CSG track pieces (road, curbs, sand, barriers).
// A CSG path polygon gives each of its 4 edges a quarter of V. The flat pieces only
// show their top edge, so stretch that quarter over the whole texture (v_fill on).
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D tex : source_color, repeat_enable, filter_nearest_mipmap_anisotropic;
uniform bool v_fill = true;
uniform float u_scale = 1.0;
uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	vec2 uv = vec2(UV.x * u_scale, v_fill ? (UV.y - 0.25) * 4.0 : UV.y);
	ALBEDO = texture(tex, uv).rgb * tint.rgb;
	ROUGHNESS = 1.0;
}
