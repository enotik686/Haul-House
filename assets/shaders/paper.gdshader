shader_type canvas_item;
// A crumpled client receipt: the panel's own drawing (a cream StyleBox) with
// mottled paper, two creases from being folded in a pocket, and a torn
// zigzag bottom edge.

uniform float crease = 0.14;
uniform float tear = 10.0;
// The panel size in pixels (set by the results screen): StyleBoxFlat has no UVs.
uniform vec2 size = vec2(560.0, 700.0);

varying vec2 local;

void vertex() {
	local = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec4 c = COLOR;
	vec2 uv = local / max(size, vec2(1.0));
	// Outside the paper: its drop shadow, left as it is.
	if (uv.x >= 0.0 && uv.y >= 0.0 && uv.x <= 1.0 && uv.y <= 1.0) {
		// Torn bottom: a zigzag of small teeth.
		float teeth = abs(fract(uv.x * tear * 4.0) - 0.5) * 2.0;
		if (uv.y > 1.0 - 0.012 * teeth - 0.004) {
			discard;
		}
		float mottle = noise(uv * vec2(18.0, 30.0)) * 0.06 + noise(uv * 90.0) * 0.03;
		// Creases: one across, one slanted; light on one side, shadow on the other.
		float d1 = uv.y - 0.36 - uv.x * 0.04;
		float d2 = uv.x - 0.62 + uv.y * 0.08;
		float k1 = 1.0 - smoothstep(0.0, 0.012, abs(d1));
		float k2 = 1.0 - smoothstep(0.0, 0.01, abs(d2));
		float s = (d1 > 0.0 ? -crease : crease * 0.6) * k1 + (d2 > 0.0 ? -crease * 0.8 : crease * 0.5) * k2;
		c.rgb *= 1.0 - mottle + s;
	}
	COLOR = c;
}
