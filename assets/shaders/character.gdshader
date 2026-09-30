shader_type spatial;
// A Kenney Mini Character in the player's outfit. The head (face and hair)
// keeps the model's own colormap; the body is recoloured per vertex region,
// baked by CharacterModel into COLOR and UV2:
//   COLOR.r  region: 0 head, 0.25 torso, 0.5 arms, 0.75 legs
//   COLOR.g  the region's mean colormap brightness (keeps the model's shading)
//   COLOR.b  along the limb: arms 0 shoulder -> 1 hand, legs 0 foot -> 1 hip
//   UV2      the rest-pose position (x, y): patterns stay on the cloth
// Toon lit, like every actor in the diorama.
render_mode diffuse_toon, specular_toon;

uniform sampler2D colormap : source_color, filter_nearest;
uniform vec4 skin_color : source_color = vec4(0.96, 0.78, 0.62, 1.0);
uniform vec4 top_color : source_color = vec4(0.31, 0.63, 1.0, 1.0);
uniform vec4 top_color2 : source_color = vec4(0.1, 0.1, 0.12, 1.0);
uniform vec4 sleeve_color : source_color = vec4(0.31, 0.63, 1.0, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.2, 0.3, 0.55, 1.0);
uniform vec4 bottom_color2 : source_color = vec4(0.1, 0.1, 0.12, 1.0);
// 0 plain, 1 stripes, 2 overalls, 3 vest (sleeves in sleeve_color)
uniform int top_style = 0;
// 0 plain, 1 plaid, 2 track stripe, 3 cargo pockets
uniform int bottom_style = 0;
// Sleeves reach this far down the arm (0.35 tee, 0.72 long); hands are skin.
uniform float sleeve_len = 0.72;
// Trousers reach down to this (0 = ankles; 0.55 = shorts).
uniform float pant_len = 0.0;
uniform float rim_amount = 0.35;

varying vec4 region;
varying vec2 rest;

void vertex() {
	region = COLOR;
	rest = UV2;
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec3 tex = texture(colormap, UV).rgb;
	vec3 col = tex;
	float r = region.r;
	// The model's light/dark swatches as shading on the new colour.
	float shade = clamp(luma(tex) / max(region.g, 0.05), 0.7, 1.25);
	if (r > 0.12 && r < 0.37) {
		// Torso.
		vec3 c = top_color.rgb;
		if (top_style == 1 && fract(rest.y * 26.0) > 0.55) {
			c = top_color2.rgb;
		} else if (top_style == 2 && rest.y > 0.29) {
			c = top_color2.rgb;
		}
		col = c * shade;
	} else if (r > 0.37 && r < 0.62) {
		// Arms: sleeve, then skin down to the hand.
		float t = region.b;
		vec3 c = top_style == 3 || top_style == 2 ? sleeve_color.rgb : top_color.rgb;
		if (top_style == 2) {
			c = top_color2.rgb;
		}
		if (top_style == 1 && fract(rest.x * 26.0) > 0.55) {
			c = top_color2.rgb;
		}
		col = (t > sleeve_len ? skin_color.rgb : c) * shade;
	} else if (r > 0.62) {
		// Legs: shoes keep the model's colours, then skin (shorts), then cloth.
		float t = region.b;
		if (t > 0.36) {
			vec3 c = bottom_color.rgb;
			float ax = abs(rest.x);
			if (bottom_style == 1 && (fract(rest.y * 30.0) < 0.22 || fract(rest.x * 30.0) < 0.22)) {
				c = bottom_color2.rgb;
			} else if (bottom_style == 2 && ax > 0.115) {
				c = bottom_color2.rgb;
			} else if (bottom_style == 3 && ax > 0.11 && t > 0.5 && t < 0.72) {
				c = bottom_color2.rgb;
			}
			col = (t < pant_len ? skin_color.rgb : c) * shade;
		}
	}
	ALBEDO = col;
	ROUGHNESS = 0.6;
	RIM = rim_amount;
	RIM_TINT = 0.4;
}
