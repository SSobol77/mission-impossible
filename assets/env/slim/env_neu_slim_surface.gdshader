// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Slim version of pal_neu_surface.gdshader (M8-82): palette colours, on the ground and water of the river valley the
// baked picture. The camouflage of the clans stays on aircraft that use this shader.
shader_type spatial;
render_mode vertex_lighting, diffuse_lambert, specular_disabled;

uniform sampler2D palette : source_color, filter_nearest, repeat_disable;
uniform float autumn_paint : hint_range(0.0, 1.0) = 0.0;
uniform float winter_paint : hint_range(0.0, 1.0) = 0.0;

#include "res://assets/palette/pal_neu_paint.gdshaderinc"
#include "res://assets/env/sky/env_neu_cloud_shadow.gdshaderinc"
#include "res://assets/env/slim/env_neu_slim_ground.gdshaderinc"

varying vec3 rest_position;
varying vec3 rest_normal;
varying vec3 cloud_tone;

void vertex() {
	rest_position = VERTEX;
	rest_normal = NORMAL;
	cloud_tone = cloud_shade((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec2 cell = floor(UV * 16.0);
	int slot = int(cell.x + 16.0 * mod(cell.y, 2.0));
	int shade = int(floor(cell.y * 0.5));
	vec3 n = normalize(rest_normal);
	bool ground = (slot == 8 && shade != 2) || slot == 9 || (slot == 10 && shade == 1) || (slot == 11 && n.y > 0.85)
		|| slot == 13 || (slot == 12 && rest_position.y < 0.0);
	vec3 colour;
	if (ground) {
		colour = slim_ground_colour(rest_position.xz);
	} else {
		colour = texture(palette, UV).rgb;
		if (autumn_paint > 0.0 && (slot == 3 || slot == 23)) {
			colour = mix(colour, paint_shown(autumn_camouflage(rest_position, n, 1.0)), autumn_paint);
		} else if (autumn_paint > 0.0 && slot == 5) {
			colour = mix(colour, paint_shown(autumn_belly(rest_position, n)), autumn_paint);
		} else if (winter_paint > 0.0 && (slot == 0 || slot == 20)) {
			colour = mix(colour, paint_shown(winter_camouflage(rest_position, n, 1.0, 0.05)), winter_paint);
		} else if (winter_paint > 0.0 && slot == 2) {
			colour = mix(colour, paint_shown(vec3(0.190, 0.240, 0.300)), winter_paint);
		} else if (winter_paint > 0.0 && (slot == 1 || slot == 19)) {
			colour = mix(colour, paint_shown(vec3(0.700, 0.750, 0.800)), winter_paint);
		}
	}
	ALBEDO = colour * cloud_tone;
	ROUGHNESS = 0.9;
}
