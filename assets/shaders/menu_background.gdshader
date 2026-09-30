shader_type canvas_item;
// Main menu backdrop, cartoon suburbia at night: an indigo sky with twinkling
// stars and a big moon, rolling hills with a row of little houses whose windows
// blink on and off, a picket fence, fireflies drifting over the lawn, a warm
// halo behind the title and a vignette. One full-screen rect.

uniform vec2 halo_centre = vec2(0.5, 0.22);
uniform float aspect = 1.7778;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float stars(vec2 uv, float scale) {
	vec2 p = uv * vec2(scale * aspect, scale);
	vec2 cell = floor(p);
	float h = hash21(cell);
	if (h < 0.93) {
		return 0.0;
	}
	vec2 s = vec2(0.2 + 0.6 * hash21(cell + 3.1), 0.2 + 0.6 * hash21(cell + 7.7));
	float d = length(fract(p) - s);
	float tw = 0.55 + 0.45 * sin(TIME * (1.0 + 3.0 * h) + h * 50.0);
	return smoothstep(0.07, 0.0, d) * tw;
}

// Fireflies: a jittered grid drifting sideways, each bobbing and pulsing.
float flies(vec2 uv, float scale, float seed) {
	vec2 p = uv * vec2(scale * aspect, scale);
	p.x += TIME * 0.12;
	vec2 cell = floor(p);
	float h = hash21(cell + seed);
	if (h < 0.75) {
		return 0.0;
	}
	vec2 s = vec2(0.5 + 0.3 * sin(TIME * 0.7 + h * 20.0), 0.5 + 0.3 * cos(TIME * 0.9 + h * 30.0));
	float d = length(fract(p) - s);
	float pulse = smoothstep(0.2, 1.0, sin(TIME * (1.2 + h) + h * 60.0));
	return smoothstep(0.1, 0.0, d) * pulse;
}

void fragment() {
	vec2 uv = UV;
	float x = (uv.x - 0.5) * aspect;
	// Sky: deep indigo above, lilac haze at the horizon.
	vec3 col = mix(vec3(0.11, 0.13, 0.33), vec3(0.36, 0.3, 0.6), smoothstep(0.0, 0.75, uv.y));
	col += vec3(1.0) * stars(uv, 26.0) * (1.0 - smoothstep(0.3, 0.7, uv.y)) * 0.9;
	// The moon, upper right, with a soft glow.
	vec2 mc = vec2(0.34 * aspect, 0.2);
	float md = length(vec2(x, uv.y) - mc);
	col += vec3(0.66, 0.78, 1.0) * exp(-md * md * 30.0) * 0.35;
	col = mix(col, vec3(0.95, 0.96, 1.0), smoothstep(0.075, 0.07, md));
	col = mix(col, vec3(0.83, 0.86, 0.95), smoothstep(0.02, 0.017, length(vec2(x, uv.y) - mc - vec2(0.02, -0.015))) * 0.6);
	// Warm halo behind the title.
	float halo = length((uv - halo_centre) * vec2(aspect, 1.0));
	col += vec3(1.0, 0.78, 0.35) * exp(-halo * halo * 10.0) * (0.16 + 0.03 * sin(TIME * 1.1));
	// Far hills with a row of houses.
	float hill = 0.72 + 0.03 * sin(x * 2.3 + 1.0) + 0.02 * sin(x * 5.1);
	float cellw = 0.19;
	float cx = floor(x / cellw);
	float fx = fract(x / cellw);
	float hh = hash21(vec2(cx, 2.0));
	float roof_h = 0.055 + 0.03 * hh;
	float wall = step(0.18, fx) * step(fx, 0.82) * step(hash21(vec2(cx, 9.0)), 0.8);
	float roof = hill - roof_h - 0.035 * (1.0 - abs(fx - 0.5) / 0.36);
	float house = wall * step(roof, uv.y) * step(abs(fx - 0.5), 0.36);
	vec3 far = vec3(0.13, 0.12, 0.3);
	col = mix(col, far, max(step(hill, uv.y), house));
	// Windows: blink on and off slowly.
	vec2 wv = vec2(fract(fx * 3.0), (uv.y - (hill - roof_h + 0.012)) / 0.025);
	float win = wall * step(0.35, wv.x) * step(wv.x, 0.75) * step(0.0, wv.y) * step(wv.y, 1.0) * step(0.26, fx) * step(fx, 0.74);
	float on = step(0.45, fract(hash21(vec2(cx, floor(fx * 3.0))) + TIME * 0.03));
	col = mix(col, vec3(1.0, 0.78, 0.35), win * on);
	// Near lawn and a picket fence.
	float lawn = 0.86 + 0.02 * sin(x * 1.7 + 2.0);
	float px = fract(x * 16.0);
	float picket = step(0.3, px) * step(px, 0.7) * step(lawn - 0.06 + 0.012 * (1.0 - abs(px - 0.5) * 5.0), uv.y);
	float rail = step(abs(uv.y - (lawn - 0.035)), 0.005);
	col = mix(col, vec3(0.8, 0.8, 0.92) * 0.55, max(picket, rail) * step(uv.y, lawn));
	col = mix(col, vec3(0.1, 0.22, 0.24), step(lawn, uv.y));
	// Fireflies over the lawn.
	float glow = flies(uv, 12.0, 0.0) + flies(uv, 7.0, 13.0) * 1.3;
	col += vec3(1.0, 0.92, 0.4) * glow * smoothstep(0.5, 0.8, uv.y);
	// Vignette.
	float v = length((uv - 0.5) * vec2(1.0, 1.1));
	col *= 1.0 - smoothstep(0.5, 1.0, v) * 0.6;
	COLOR = vec4(col, 1.0);
}
