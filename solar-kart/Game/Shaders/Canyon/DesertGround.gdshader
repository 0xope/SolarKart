// The whole desert floor is one quad. Colour patches, wind ripples and cracked mud
// come from one small tiling texture sampled at different scales.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D detail : repeat_enable, filter_nearest_mipmap;
uniform sampler2D patches : repeat_enable, filter_nearest_mipmap;   // soft noise, 3 m per pixel
uniform vec3 sand : source_color = vec3(0.90, 0.58, 0.32);
uniform vec3 pale : source_color = vec3(0.97, 0.72, 0.45);
uniform vec3 rust : source_color = vec3(0.74, 0.39, 0.24);

varying vec2 w;

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float a = floor(texture(patches, w / 384.0).r * 7.0) / 7.0;
	vec3 c = mix(rust, sand, smoothstep(0.18, 0.46, a));
	c = mix(c, pale, smoothstep(0.52, 0.80, a));
	vec3 d = texture(detail, w / 8.0).rgb - 0.5;
	float ripple = texture(detail, w / 21.0).g - 0.5;
	float dry = smoothstep(0.42, 0.22, a);            // mud cracks only in the dark hollows
	ALBEDO = c * (1.0 + d.r * 0.55 + ripple * 0.5 * (1.0 - dry) + d.b * 1.1 * dry);
	ROUGHNESS = 1.0;
}
