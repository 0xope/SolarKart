// Clear daytime sky in soft pixel bands. No TIME here, so it is only built once.
shader_type sky;

uniform vec3 top : source_color = vec3(0.04, 0.25, 0.74);
uniform vec3 middle : source_color = vec3(0.12, 0.50, 0.95);
uniform vec3 low : source_color = vec3(0.45, 0.78, 1.0);
uniform vec3 horizon : source_color = vec3(0.74, 0.91, 1.0);

void sky() {
	float y = max(EYEDIR.y, 0.0);
	float grain = fract(sin(dot(floor(EYEDIR.xz * 160.0), vec2(12.99, 78.23))) * 43758.5) - 0.5;
	float e = floor((y + grain * 0.006) * 44.0) / 44.0;
	vec3 c = mix(horizon, low, smoothstep(0.0, 0.14, e));
	c = mix(c, middle, smoothstep(0.10, 0.42, e));
	COLOR = mix(c, top, smoothstep(0.38, 0.95, e));
}
