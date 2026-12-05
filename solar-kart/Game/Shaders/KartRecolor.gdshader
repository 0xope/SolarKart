shader_type spatial;

// Repaints a textured kart without losing its shading, decals or details.
// Used by KartStyler for skins on karts whose paint lives in a texture atlas
// (Apex GT, Toon Turbo). Two ways to find the "paint" pixels in the texture:
//   mode 0 = pixels close to body_hue (e.g. the blue of the toon kart)
//   mode 1 = light, unsaturated pixels (e.g. the white panels of the Apex)
// Pixels close to trim_hue become the accent colour (optionally glowing).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform int mode = 0;
uniform float body_hue = 0.66;
uniform float trim_hue = 0.08;
uniform float hue_tol = 0.07;
uniform float body_ref_v = 0.82;   // brightness of the original paint (keeps the shading)
uniform float trim_ref_v = 0.95;
uniform vec4 paint : source_color = vec4(1.0);
uniform vec4 accent : source_color = vec4(1.0);
uniform bool accent_glow = false;
uniform float paint_metallic = 0.2;
uniform float paint_roughness = 0.45;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

float hue_near(float h, float target) {
	float d = abs(h - target);
	d = min(d, 1.0 - d);
	return 1.0 - smoothstep(hue_tol * 0.6, hue_tol, d);
}

void fragment() {
	vec3 lin = texture(albedo_tex, UV).rgb;
	vec3 srgb = pow(max(lin, vec3(0.0)), vec3(1.0 / 2.2));
	vec3 hsv = rgb2hsv(srgb);
	float body = 0.0;
	if (mode == 0) {
		body = hue_near(hsv.x, body_hue) * smoothstep(0.25, 0.45, hsv.y);
	} else {
		body = (1.0 - smoothstep(0.1, 0.22, hsv.y)) * smoothstep(0.55, 0.78, hsv.z);
	}
	float trim = hue_near(hsv.x, trim_hue) * smoothstep(0.3, 0.5, hsv.y) * (1.0 - body);
	float shade_b = pow(clamp(hsv.z / max(body_ref_v, 0.01), 0.0, 1.15), 2.2);
	float shade_t = pow(clamp(hsv.z / max(trim_ref_v, 0.01), 0.0, 1.15), 2.2);
	vec3 col = lin;
	col = mix(col, paint.rgb * shade_b, body);
	col = mix(col, accent.rgb * shade_t, trim);
	ALBEDO = col;
	METALLIC = mix(0.15, paint_metallic, body);
	ROUGHNESS = mix(0.6, paint_roughness, body);
	if (accent_glow) {
		EMISSION = accent.rgb * trim * 1.6;
	}
}
