shader_type canvas_item;
// Fog of war over a cutaway house. Rooms with a player are only lightly dimmed
// and get a soft light circle around each player standing in them; every
// other room is dimmed heavily. Outside all rooms (yard, sky) nothing is
// dimmed. Coordinates are house space: the Fog node sits at the house origin.

const int MAX_ROOMS = 16;
const int MAX_LIGHTS = 4;

uniform vec4 rooms[MAX_ROOMS];        // x, y, width, height
uniform float room_lit[MAX_ROOMS];    // 1 = a player is inside
uniform int room_count = 0;
uniform vec2 lights[MAX_LIGHTS];      // player light centers
uniform float light_scale[MAX_LIGHTS]; // per-player radius multiplier (flashlight)
uniform float light_room[MAX_LIGHTS]; // room index each light belongs to
uniform int light_count = 0;
uniform float light_radius = 230.0;
uniform float dim_dark = 0.9;
uniform float dim_lit = 0.26;
uniform vec3 fog_color : source_color = vec3(0.012, 0.02, 0.055);

varying vec2 world;

void vertex() {
	world = VERTEX;
}

void fragment() {
	float a = 0.0;
	for (int i = 0; i < room_count; i++) {
		vec4 r = rooms[i];
		if (world.x >= r.x && world.x < r.x + r.z && world.y >= r.y && world.y < r.y + r.w) {
			if (room_lit[i] > 0.5) {
				a = dim_lit;
				for (int j = 0; j < light_count; j++) {
					if (abs(light_room[j] - float(i)) < 0.5) {
						float d = distance(world, lights[j]) / (light_radius * max(light_scale[j], 0.01));
						a = min(a, dim_lit * smoothstep(0.15, 1.0, d));
					}
				}
			} else {
				a = dim_dark;
			}
			break;
		}
	}
	COLOR = vec4(fog_color, a);
}
