// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Slim version of env_neu_biome_ground.gdshader (M8-82).
shader_type spatial;
render_mode vertex_lighting, diffuse_lambert, specular_disabled;

#include "res://assets/env/sky/env_neu_cloud_shadow.gdshaderinc"
#include "res://assets/env/slim/env_neu_slim_ground.gdshaderinc"

varying vec2 ground_at;
varying vec3 world_at;

void vertex() {
	ground_at = VERTEX.xz;
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = slim_ground_colour(ground_at) * cloud_shade(world_at);
	ROUGHNESS = 1.0;
}
