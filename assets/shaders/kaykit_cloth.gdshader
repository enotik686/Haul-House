shader_type spatial;
// KayKit characters share one palette texture per character. For the outfit
// colours, every texel that is not skin is recoloured to `cloth`, keeping its
// brightness so folds, belts and seams still read; skin (warm, mid-saturated,
// bright) keeps the texture. Toon lit like the rest of the cartoon look.
render_mode diffuse_toon, specular_toon;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec4 cloth : source_color = vec4(1.0);
// 0 = the texture as is, 1 = fully the outfit colour.
uniform float recolor = 0.85;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = mx > 0.0 ? (mx - mn) / mx : 0.0;
	bool skin = c.r > c.g && c.g > c.b && sat > 0.15 && sat < 0.62 && mx > 0.42;
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 dyed = cloth.rgb * (0.4 + 1.2 * lum);
	ALBEDO = skin ? c : mix(c, dyed, recolor);
	ROUGHNESS = 0.9;
}
