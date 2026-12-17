// Pixel sunset: banded purple -> magenta -> orange sky, a blocky sun and soft rays.
// No TIME in here, so Godot only has to build the sky light once.
shader_type sky;

uniform vec3 sun_dir = vec3(0.82, 0.205, 0.545);
uniform vec3 top : source_color = vec3(0.20, 0.09, 0.42);
uniform vec3 upper : source_color = vec3(0.47, 0.16, 0.60);
uniform vec3 middle : source_color = vec3(0.86, 0.25, 0.52);
uniform vec3 low : source_color = vec3(1.0, 0.46, 0.22);
uniform vec3 horizon : source_color = vec3(1.0, 0.70, 0.28);
uniform vec3 ground : source_color = vec3(0.94, 0.50, 0.42);
uniform vec3 sun_core : source_color = vec3(1.0, 0.96, 0.62);
uniform vec3 sun_rim : source_color = vec3(1.0, 0.78, 0.22);
uniform float sun_size = 0.105;

void sky() {
	vec3 s = normalize(sun_dir);
	float y = EYEDIR.y;
	// bands with a dithered edge, like a 16-bit sky
	float grain = fract(sin(dot(floor(EYEDIR.xz * 160.0), vec2(12.99, 78.23))) * 43758.5) - 0.5;
	float e = floor((max(y, 0.0) + grain * 0.006) * 46.0) / 46.0;
	vec3 c = mix(horizon, low, smoothstep(0.0, 0.11, e));
	c = mix(c, middle, smoothstep(0.09, 0.26, e));
	c = mix(c, upper, smoothstep(0.22, 0.48, e));
	c = mix(c, top, smoothstep(0.45, 0.9, e));

	float facing = dot(EYEDIR, s);
	if (facing > 0.5) {                                        // glow and rays only near the sun
		vec3 right = normalize(cross(s, vec3(0.0, 1.0, 0.0)));
		vec3 up = cross(right, s);
		float edge = smoothstep(0.5, 0.64, facing);
		vec2 p = vec2(dot(EYEDIR, right), dot(EYEDIR, up)) / facing;
		float r = length(p);
		float a = atan(p.y, p.x);
		float ray = step(0.5, fract(a / TAU * 14.0 + 0.1));
		c += vec3(1.0, 0.48, 0.12) * edge * (exp(-r * 4.2) * 0.42 + ray * exp(-r * 3.0) * 0.10);
		vec2 q = floor(p / sun_size * 13.0 + 0.5) / 13.0;       // chunky sun pixels
		float d = length(q);
		c = mix(c, sun_rim, step(d, 1.0));
		c = mix(c, sun_core, step(d, 0.84));
	}
	COLOR = y < -0.015 ? ground : min(c, vec3(1.0));
}
