// Seagulls, all drawn in one call (MultiMesh). COLOR.a = how far out on the wing.
// INSTANCE_CUSTOM: x = wing phase (radians), y = flap strength (0 glide .. 1 beating).
// The script owns the phase, so the beat stays even however fast the bird flies.
shader_type spatial;
render_mode unshaded, cull_disabled;

void vertex() {
	float beat = sin(INSTANCE_CUSTOM.x - COLOR.a * 1.1);          // tips follow the shoulder
	float w = COLOR.a;
	VERTEX.y += w * (mix(0.42, beat * 1.25 + 0.12, INSTANCE_CUSTOM.y));
	VERTEX.x *= 1.0 - w * abs(beat) * 0.16 * INSTANCE_CUSTOM.y;   // wings shorten as they bend
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	// underside a little darker: reads as a solid bird, not a paper cut-out
	ALBEDO = COLOR.rgb * (FRONT_FACING ? 1.0 : 0.84);
}
