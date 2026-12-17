// Every building in Solar City, near and far, in one material.
// UV = metres along the wall and up from the street, UV2.x = building number,
// vertex colour = wall paint, vertex alpha = window style (0 .2 .4 .6 .8, 1 = plain).
// Windows are computed, not textured: no two buildings repeat, and far away they
// melt into an average colour instead of flickering.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform vec3 glass_low : source_color = vec3(0.10, 0.30, 0.62);
uniform vec3 glass_high : source_color = vec3(0.36, 0.80, 0.98);
uniform vec3 lit_warm : source_color = vec3(1.0, 0.83, 0.45);
uniform vec3 lit_cool : source_color = vec3(0.50, 0.95, 1.0);

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}

void vertex() {
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	vec3 wall = COLOR.rgb;
	float a = COLOR.a;
	if (a > 0.9) {
		ALBEDO = wall;
	} else {
		float seed = UV2.x;
		// size of one window bay and the share of it that is glass
		vec2 bay = vec2(3.0, 3.5);
		vec4 hole = vec4(0.20, 0.22, 0.80, 0.80);               // punched windows
		if (a > 0.7) { bay = vec2(1.5, 3.5); hole = vec4(0.26, 0.0, 1.0, 0.90); }        // fins
		else if (a > 0.5) { bay = vec2(3.0, 3.5); hole = vec4(0.07, 0.08, 1.0, 1.0); }   // all glass
		else if (a > 0.3) { bay = vec2(6.0, 3.5); hole = vec4(0.04, 0.34, 1.0, 0.92); }  // ribbons
		else if (a > 0.1) { bay = vec2(3.0, 7.0); hole = vec4(0.16, 0.08, 0.84, 0.92); } // tall windows
		bool shop = UV.y < 4.2 && UV2.y > 0.5;                  // street level of near buildings
		if (shop) { bay = vec2(6.0, 4.2); hole = vec4(0.06, 0.10, 0.94, 0.74); }
		vec2 g = UV / bay;
		vec2 id = floor(g);
		vec2 f = g - id;
		vec2 w = fwidth(g);
		float near = clamp(1.5 - max(w.x, w.y) * 2.2, 0.0, 1.0);
		float share = (hole.z - hole.x) * (hole.w - hole.y);
		float inside = step(hole.x, f.x) * step(f.x, hole.z) * step(hole.y, f.y) * step(f.y, hole.w);
		float mask = mix(share, inside, near);

		float h = hash(id + seed * 7.0);
		float up = clamp(UV.y / 110.0, 0.0, 1.0);
		// sky mirrored in the glass: brighter with height, with a slanted glint
		vec3 glass = mix(glass_low, glass_high, 0.18 + up * 0.55 + (h - 0.5) * 0.34 * near);
		float glint = step(0.80, fract((UV.x + UV.y * 0.6) / 37.0 + seed * 0.37));
		glass += vec3(0.16, 0.22, 0.26) * glint;
		// people at work: some rooms are lit, and a few of those switch on and off
		float clock = step(0.5, fract(TIME * 0.035 + h * 41.0));
		float lit = step(0.80, h) * (h > 0.92 ? clock : 1.0) * near;
		vec3 room = fract(seed * 0.618) > 0.42 ? lit_warm : lit_cool;
		glass = mix(glass, room, lit * 0.92);
		if (shop) {
			glass = mix(lit_warm, lit_cool, step(0.62, hash(vec2(id.x, seed)))) * (0.80 + 0.2 * step(0.5, fract(f.x * 3.0)));
			lit = 1.0;
			// coloured name board over the window
			float board = step(0.78, f.y) * step(0.05, f.x) * step(f.x, 0.95);
			float pick = fract(seed * 0.37 + id.x * 0.29);
			vec3 paint = pick < 0.25 ? vec3(0.05, 0.16, 0.62) : (pick < 0.5 ? vec3(0.62, 0.04, 0.10) : (pick < 0.75 ? vec3(0.02, 0.36, 0.42) : vec3(0.30, 0.05, 0.50)));
			wall = mix(wall, paint, board * near);
		}
		ALBEDO = mix(wall, glass, mask);
		EMISSION = glass * mask * lit * 0.30;
	}
	ROUGHNESS = 1.0;
}
