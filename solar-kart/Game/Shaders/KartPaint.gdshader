shader_type spatial;
// Premium paint for kart skins (KartStyler._mat). Lit like a normal material, plus
// optional finishes that make the better skins worth it:
//   rim     coloured edge light (chrome, pearl, candy)
//   pearl   colour shifts with the viewing angle
//   flakes  twinkling metal flakes / stars
//   sweep   a band of light that glides over the body (gold, solar)
//   glow    glowing trim, optionally pulsing
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float metallic = 0.2;
uniform float roughness = 0.45;
uniform vec4 rim_color : source_color = vec4(1.0);
uniform float rim = 0.0;
uniform float rim_power = 3.0;
uniform float pearl = 0.0;
uniform vec4 flake_color : source_color = vec4(1.0);
uniform float flakes = 0.0;
uniform vec4 sweep_color : source_color = vec4(1.0);
uniform float sweep = 0.0;
uniform vec4 glow_color : source_color = vec4(0.0);
uniform float glow = 0.0;
uniform float pulse = 0.0;

varying vec3 body_pos;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }

void vertex() {
	// position on the body in metres (sticks to the kart as it drives)
	body_pos = VERTEX * length(MODEL_MATRIX[0].xyz);
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	vec3 base = albedo.rgb;
	if (pearl > 0.0) {
		vec3 shift = 0.5 + 0.5 * cos(6.2832 * (fres * 1.4 + vec3(0.0, 0.33, 0.67)));
		base = mix(base, base * 0.6 + shift * 0.5, fres * pearl);
	}
	ALBEDO = base;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	vec3 em = rim_color.rgb * fres * rim;
	if (flakes > 0.0) {
		vec3 cell = floor(body_pos * 22.0);
		float h = hash(cell);
		float tw = step(1.0 - 0.1 * flakes, h) * (0.5 + 0.5 * sin(TIME * 4.0 + h * 60.0));
		em += flake_color.rgb * tw * 1.6;
	}
	if (sweep > 0.0) {
		float s = fract(dot(body_pos, vec3(0.35, 0.2, 0.45)) * 0.45 - TIME * 0.3);
		float band = smoothstep(0.0, 0.035, s) * smoothstep(0.1, 0.035, s);
		em += sweep_color.rgb * band * sweep * 1.4;
	}
	if (glow > 0.0) {
		em += glow_color.rgb * glow * (1.0 + pulse * 0.55 * sin(TIME * 3.2));
	}
	EMISSION = em;
}
