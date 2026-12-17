// Snowy pines, instanced. Paint comes from a small texture (UV), movement from UV2:
// x = height in the tree (0 root .. 1 tip), y = how far out on a branch.
// Snow and branch of one tier share the same weights, so they never come apart.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D paint : source_color, filter_nearest_mipmap, repeat_disable;
uniform float wind = 0.7;

void vertex() {
	vec2 at = MODEL_MATRIX[3].xz;
	float phase = dot(at, vec2(0.173, 0.119));
	float big = length(MODEL_MATRIX[0].xyz);
	// every tree gets its own turn, so one model does not look copied
	float turn = floor(fract(sin(dot(at, vec2(12.99, 78.23))) * 43758.5) * 4.0) * 1.5708 + 0.35;
	mat2 r = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	VERTEX.xz = r * VERTEX.xz;
	NORMAL.xz = r * NORMAL.xz;
	float trunk = UV2.x * UV2.x * wind / (big * big);           // tall trees move less
	VERTEX.x += sin(TIME * 1.1 + phase) * trunk * 0.26;
	VERTEX.z += sin(TIME * 0.8 + phase * 1.7) * trunk * 0.15;
	VERTEX.y += sin(TIME * 1.9 + phase + UV2.x * 5.0) * UV2.y * wind * 0.09;
}

void fragment() {
	ALBEDO = texture(paint, UV).rgb;
	ROUGHNESS = 1.0;
}
