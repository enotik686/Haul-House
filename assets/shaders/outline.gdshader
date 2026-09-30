shader_type spatial;
// Inverted-hull outline, used as a GeometryInstance3D.material_overlay: the
// mesh is drawn again, pushed out along its normals in world space (so the
// width does not stretch with non-uniform model scale) with front faces
// culled, leaving a coloured rim around the silhouette. Only players (their
// colour), loot (yellow) and monsters (their glow) get one; see docs/roadmap.md.
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.89, 0.48, 1.0);
uniform float width = 0.012;
uniform float energy = 1.0;

void vertex() {
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	world.xyz += n * width;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * world;
}

void fragment() {
	ALBEDO = color.rgb * energy;
}
