shader_type canvas_item;
// Lightweight Bodycam lens post-process shader (Vega 7 safe: single pass, no blur loops).
// Subtle wide-angle fisheye barrel distortion, edge chromatic aberration, sensor grain, vignette.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform float fisheye : hint_range(0.0, 0.25) = 0.075;
uniform float chroma : hint_range(0.0, 0.01) = 0.0020;
uniform float grain : hint_range(0.0, 0.1) = 0.024;
uniform float vignette : hint_range(0.0, 0.6) = 0.24;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	vec2 centered = SCREEN_UV * 2.0 - 1.0;
	float r2 = dot(centered, centered);
	vec2 distorted = centered * (1.0 + fisheye * r2);
	vec2 uv = distorted * 0.5 + 0.5;

	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		COLOR = vec4(0.02, 0.02, 0.02, 1.0);
	} else {
		vec2 ca = centered * chroma * r2;
		float r = texture(screen_texture, uv + ca).r;
		float g = texture(screen_texture, uv).g;
		float b = texture(screen_texture, uv - ca).b;
		vec3 col = vec3(r, g, b);

		float n = (hash(uv * 512.0 + vec2(fract(TIME * 37.0), fract(TIME * 19.0))) - 0.5) * grain;
		col += vec3(n);

		float vig = 1.0 - smoothstep(0.55, 1.45, length(centered)) * vignette;
		COLOR = vec4(col * vig, 1.0);
	}
}
