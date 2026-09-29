shader_type sky;
// Night over the haunted street: a deep blue gradient with twinkling stars and
// a big moon; `dawn` (0..1) warms the horizon and fades the stars, so the sky
// is the shift clock.

uniform float dawn : hint_range(0.0, 1.0) = 0.0;
uniform vec3 moon_dir = vec3(-0.35, 0.45, -0.82);

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = clamp(d.y, -0.2, 1.0);
	vec3 night_top = vec3(0.012, 0.02, 0.07);
	vec3 night_hor = vec3(0.09, 0.08, 0.2);
	vec3 dawn_top = vec3(0.16, 0.2, 0.42);
	vec3 dawn_hor = vec3(0.98, 0.55, 0.35);
	vec3 top = mix(night_top, dawn_top, dawn);
	vec3 hor = mix(night_hor, dawn_hor, dawn);
	vec3 c = mix(hor, top, pow(clamp(up, 0.0, 1.0), 0.55));
	// Stars: a sparse grid of tiny points, twinkling.
	vec3 cell = floor(d * 160.0);
	float star = step(0.9975, hash(cell)) * smoothstep(0.02, 0.25, up);
	star *= 0.6 + 0.4 * sin(TIME * 2.0 + hash(cell + 1.0) * 40.0);
	c += vec3(0.9, 0.92, 1.0) * star * (1.0 - dawn);
	// The moon with a soft halo.
	float md = dot(d, normalize(moon_dir));
	c += vec3(0.95, 0.93, 0.82) * smoothstep(0.9985, 0.9992, md) * (1.0 - dawn * 0.7);
	c += vec3(0.35, 0.4, 0.6) * pow(max(md, 0.0), 64.0) * 0.5 * (1.0 - dawn);
	COLOR = c;
}
