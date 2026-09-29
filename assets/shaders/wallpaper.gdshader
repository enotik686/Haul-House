shader_type spatial;
// Procedural wallpaper for the diorama rooms: a pattern in world space (so it
// runs on across wall pieces), a darker wainscot panel below, a baseboard and
// a soft dark gradient towards the ceiling and the floor corners. The toy
// dollhouse look: flat colors, a little grain, no textures needed.

uniform vec4 wall_color : source_color = vec4(0.4, 0.5, 0.4, 1.0);
uniform vec4 accent : source_color = vec4(0.3, 0.4, 0.3, 1.0);
// 0 plain, 1 stripes, 2 damask, 3 checks, 4 tiles, 5 wood.
uniform int pattern = 1;
// Floor and ceiling heights of the room (world y), for the wainscot and shade.
uniform float floor_y = 0.0;
uniform float ceil_y = 2.0;
uniform float wainscot = 0.28;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float h = clamp((wpos.y - floor_y) / max(ceil_y - floor_y, 0.01), 0.0, 1.0);
	vec2 p = wpos.xy;
	vec3 base = wall_color.rgb;
	vec3 acc = accent.rgb;
	float k = 0.0;
	if (pattern == 1) {
		k = step(0.5, fract(p.x * 5.0));
	} else if (pattern == 2) {
		// Damask-ish: a diamond lattice with small medallions.
		vec2 q = fract(p * vec2(3.2, 2.4)) - 0.5;
		float d = abs(q.x) + abs(q.y);
		k = step(0.44, d) * 0.6 + (1.0 - smoothstep(0.1, 0.14, length(q))) ;
	} else if (pattern == 3) {
		vec2 q = floor(p * 4.0);
		k = mod(q.x + q.y, 2.0);
	} else if (pattern == 4) {
		vec2 q = fract(p * vec2(6.0, 6.0));
		k = 1.0 - step(0.06, min(q.x, q.y));
		base = mix(base, base * 1.05, hash(floor(p * 6.0)));
	} else if (pattern == 5) {
		float board = floor(p.x * 7.0);
		k = 1.0 - step(0.04, fract(p.x * 7.0));
		base *= 0.9 + 0.2 * hash(vec2(board, 3.0));
	}
	vec3 c = mix(base, acc, clamp(k, 0.0, 1.0) * 0.55);
	// Wainscot panel and its rail.
	float below = 1.0 - step(wainscot, h);
	c = mix(c, acc * 0.75, below);
	c = mix(c, acc * 1.25, 1.0 - smoothstep(0.0, 0.012, abs(h - wainscot)));
	// Baseboard.
	c = mix(c, vec3(0.16, 0.12, 0.1), 1.0 - step(0.035, h));
	// Soft shade under the ceiling.
	c *= mix(1.0, 0.72, smoothstep(0.7, 1.0, h));
	// Paper grain.
	c *= 0.96 + 0.08 * hash(floor(p * 90.0));
	ALBEDO = c;
	ROUGHNESS = 0.92;
}
