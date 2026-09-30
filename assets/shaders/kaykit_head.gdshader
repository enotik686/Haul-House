shader_type spatial;
// The head of a KayKit figure with its own hair colour and skin tone, so the
// few bodies of the free pack make twelve different looks (PeopleModel.LOOK_TINTS).
// Skin (warm, mid-saturated, bright) is tinted towards `skin`; eyes and mouth
// (very dark) and eye whites (bright and grey) keep the texture; everything
// else (hair, beard, brows) becomes `hair`, keeping its brightness.
render_mode diffuse_toon, specular_toon;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec4 hair : source_color = vec4(0.35, 0.22, 0.12, 1.0);
uniform vec4 skin : source_color = vec4(0.96, 0.78, 0.64, 1.0);
// How much of the texture's own shading the new colours keep.
uniform float keep_shade = 0.9;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = mx > 0.0 ? (mx - mn) / mx : 0.0;
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	bool is_skin = c.r > c.g && c.g > c.b && sat > 0.15 && sat < 0.62 && mx > 0.42;
	bool eyes = mx < 0.16 || (sat < 0.12 && mx > 0.8);
	vec3 outc = c;
	if (is_skin) {
		// The texture's skin is about lum 0.7: keep its light and shadow.
		outc = skin.rgb * mix(1.0, lum / 0.7, keep_shade);
	} else if (!eyes) {
		outc = hair.rgb * (0.45 + 1.1 * lum);
	}
	ALBEDO = clamp(outc, 0.0, 1.0);
	ROUGHNESS = 0.9;
}
