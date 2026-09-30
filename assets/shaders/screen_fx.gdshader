shader_type canvas_item;
// Full-screen overlay over the diorama (under the HUD): film grain, a
// vignette that phase 12 tints and grows when a monster is near, and a flash
// for a catch. Draws only colour with alpha, no screen read.

uniform float grain : hint_range(0.0, 0.2) = 0.04;
uniform float vignette : hint_range(0.0, 1.0) = 0.25;
uniform vec4 vignette_color : source_color = vec4(0.02, 0.02, 0.05, 1.0);
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.29, 0.29, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - 0.5;
	d.x *= 1.3;
	float v = smoothstep(0.35, 0.85, length(d)) * vignette;
	vec4 col = vec4(vignette_color.rgb, v);
	// Grain: a new noise every ~1/24 s, light and dark specks.
	float t = floor(TIME * 24.0);
	float g = hash(uv * 900.0 + t) - 0.5;
	col.rgb = mix(col.rgb, vec3(g + 0.5), grain * 2.0 * (1.0 - v));
	col.a = max(col.a, abs(g) * grain * 2.0);
	col = mix(col, vec4(flash_color.rgb, 1.0), flash * 0.6);
	COLOR = col;
}
