shader_type spatial;
// A cobweb spun in a corner: threads fanning out from the top-left corner of
// the quad and a few sagging rings across them. Faint, catches a bit of light.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 thread : source_color = vec4(0.85, 0.85, 0.9, 1.0);
uniform float strength = 0.45;

void fragment() {
	// Corner at uv (0, 0): polar coordinates from it.
	vec2 p = UV;
	float r = length(p);
	float a = atan(p.y, p.x); // 0 .. pi/2
	float spokes = abs(fract(a / (1.5708 / 7.0) + 0.5) - 0.5);
	float spoke = 1.0 - smoothstep(0.0, 0.035 / max(r, 0.05), spokes);
	// Rings sag a little between spokes.
	float sag = 0.03 * sin(a * 14.0);
	float ring = 1.0 - smoothstep(0.0, 0.012, abs(fract((r + sag) * 6.0) - 0.5) * 0.16);
	float web = max(spoke, ring * step(r, 0.95)) * (1.0 - smoothstep(0.7, 1.0, r));
	if (web < 0.05) {
		discard;
	}
	ALBEDO = thread.rgb;
	ALPHA = web * strength;
}
