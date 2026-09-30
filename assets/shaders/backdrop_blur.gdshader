shader_type canvas_item;
// Frosted-glass backdrop for UI panels and menu overlays (as in our Please Stay Dead). Whatever the item
// draws (a StyleBox, a ColorRect) is used as tint over a blurred copy of the
// screen behind it: rgb = mix(blur, COLOR.rgb, COLOR.a), and any drawn pixel
// becomes opaque, so the map behind a panel never shows through sharply.
// Blur = a few taps on the screen texture's mip chain (built by Godot).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_lod : hint_range(0.0, 6.0) = 3.5;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * exp2(blur_lod);
	vec3 blur = textureLod(screen_tex, SCREEN_UV, blur_lod).rgb * 0.4;
	blur += textureLod(screen_tex, SCREEN_UV + vec2(px.x, 0.0), blur_lod).rgb * 0.15;
	blur += textureLod(screen_tex, SCREEN_UV - vec2(px.x, 0.0), blur_lod).rgb * 0.15;
	blur += textureLod(screen_tex, SCREEN_UV + vec2(0.0, px.y), blur_lod).rgb * 0.15;
	blur += textureLod(screen_tex, SCREEN_UV - vec2(0.0, px.y), blur_lod).rgb * 0.15;
	// Anti-aliased rounded corners keep a soft edge; everything else is solid.
	COLOR = vec4(mix(blur, COLOR.rgb, COLOR.a), clamp(COLOR.a * 8.0, 0.0, 1.0));
}
