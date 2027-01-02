// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Slim version of env_neu_photo_ground.gdshader (M8-82).
shader_type spatial;
render_mode vertex_lighting, diffuse_lambert, specular_disabled;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap, repeat_disable;
uniform float brightness : hint_range(0.5, 3.0) = 1.0;
uniform float saturation : hint_range(0.0, 2.0) = 1.0;

#include "res://assets/env/sky/env_neu_cloud_shadow.gdshaderinc"
#include "res://assets/env/slim/env_neu_slim_ground.gdshaderinc"

varying vec2 ground_at;
varying vec3 world_at;

void vertex() {
	ground_at = VERTEX.xz;
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 colour = texture(albedo_map, UV).rgb * brightness;
	colour = mix(vec3(dot(colour, vec3(0.299, 0.587, 0.114))), colour, saturation);
	colour *= 0.6 + 0.8 * texture(ground_detail, ground_at / SLIM_DETAIL_M).r;
	ALBEDO = slim_wooded(colour, ground_at) * cloud_shade(world_at);
	ROUGHNESS = 1.0;
}
