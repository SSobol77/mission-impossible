// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Slim version of env_neu_biome_ground.gdshader (M8-82).
shader_type spatial;
render_mode vertex_lighting, diffuse_lambert, specular_disabled;

#include "res://assets/env/slim/env_neu_slim_ground.gdshaderinc"

varying vec2 ground_at;

void vertex() {
	ground_at = VERTEX.xz;
}

void fragment() {
	ALBEDO = slim_ground_colour(ground_at);
	ROUGHNESS = 1.0;
}
