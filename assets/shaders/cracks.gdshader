shader_type spatial;
// Damage on a haulable item, drawn as a next_pass over its own materials:
// dark cracks along the edges of 3D Voronoi cells in the item's model space
// (so they stay on the item as it moves). Each cell edge has its own
// threshold, so as `wear` grows (1 - integrity) more cracks appear.
render_mode unshaded, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform float wear : hint_range(0.0, 1.0) = 0.0;
uniform float cells = 7.0;
uniform float width = 0.05;
uniform vec4 crack_color : source_color = vec4(0.07, 0.05, 0.04, 1.0);

varying vec3 p;

void vertex() {
	p = VERTEX * cells;
}

vec3 hash3(vec3 q) {
	q = vec3(dot(q, vec3(127.1, 311.7, 74.7)), dot(q, vec3(269.5, 183.3, 246.1)), dot(q, vec3(113.5, 271.9, 124.6)));
	return fract(sin(q) * 43758.5453);
}

void fragment() {
	if (wear < 0.02) {
		discard;
	}
	vec3 cell = floor(p);
	vec3 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	vec3 id1 = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 o = vec3(float(x), float(y), float(z));
				vec3 r = o + hash3(cell + o) - f;
				float d = dot(r, r);
				if (d < d1) {
					d2 = d1;
					d1 = d;
					id1 = cell + o;
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
	}
	float edge = sqrt(d2) - sqrt(d1);
	float line = 1.0 - smoothstep(width * 0.5, width, edge);
	// This cell's cracks show once wear passes its threshold.
	float shown = step(hash3(id1 * 1.7).x, wear * 1.3 - 0.1);
	float a = line * shown * 0.85;
	if (a < 0.02) {
		discard;
	}
	ALBEDO = crack_color.rgb;
	ALPHA = a;
}
