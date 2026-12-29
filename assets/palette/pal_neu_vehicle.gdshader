// Ground vehicles (M8-65, tools/gen_ground_vehicles.py): the vertex colour is the colour of the part, its alpha how much
// of it the camouflage of the clan covers. Dust climbs from the tracks, a burnt wreck is black.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

#include "res://assets/palette/pal_neu_paint.gdshaderinc"

// Winter camouflage of the Blue clans (0) or the autumn one of the Red (1).
uniform float autumn_paint : hint_range(0.0, 1.0) = 0.0;
uniform float charred : hint_range(0.0, 1.0) = 0.0;

varying vec3 rest_position;
varying vec3 rest_normal;

void vertex() {
	rest_position = VERTEX;
	rest_normal = NORMAL;
}

void fragment() {
	vec3 p = rest_position;
	vec3 n = normalize(rest_normal);
	float px = max(0.0001, length(fwidth(p)) * 0.6);
	vec3 colour = pow(COLOR.rgb, vec3(2.2));
	// The camouflage of the aircraft is made for larger bodies: here its patches are smaller. Undersides stay dark.
	vec3 at = p * 1.7 + vec3(11.0, 0.0, 5.0);
	vec3 up = vec3(n.x, max(n.y, 0.0), n.z);
	float light = clamp(colour.g / 0.46, 0.25, 1.3);
	vec3 painted = mix(winter_camouflage(at, up, light, px * 1.7), autumn_camouflage(at, up, light), autumn_paint);
	colour = mix(colour, painted, COLOR.a);
	float cloud = paint_noise(p.xz * 1.3 + p.y * 2.1);
	float grit = paint_noise(vec2(p.x + p.y, p.z - p.y) * 7.0);
	float dust = (1.0 - smoothstep(0.1, 1.5, UV.x * 8.0 + 0.7 * (cloud - 0.5))) * 0.55 + 0.1 * grit * max(n.y, 0.0);
	colour = mix(colour, vec3(0.200, 0.155, 0.100), dust);
	colour *= 0.88 + 0.24 * cloud;
	colour *= mix(vec3(1.0), vec3(0.10, 0.085, 0.075), charred);
	ALBEDO = paint_shown(colour);
	ROUGHNESS = mix(mix(0.62, 0.9, dust), 0.95, charred);
	METALLIC = 0.0;
}
