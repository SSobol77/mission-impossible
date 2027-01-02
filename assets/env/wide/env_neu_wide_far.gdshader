// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// The land behind the last chunk, seen from high up (M8-100, docs/18-wide-land.md §8). The same colours as
// `env_neu_wide_ground.gdshader`, without what nobody can see from tens of kilometres away. Around the eye, where chunks
// are drawn, the mesh sinks out of sight.
shader_type spatial;
render_mode vertex_lighting, diffuse_lambert, specular_disabled;

#include "res://assets/env/sky/env_neu_cloud_shadow.gdshaderinc"

global uniform sampler2D ground_detail : filter_linear_mipmap, repeat_enable;

uniform sampler2D land_picture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cover_map : filter_linear, repeat_disable;
uniform float picture_width = 3200.0;
uniform vec3 meadow_color : source_color = vec3(0.36, 0.44, 0.2);
uniform vec3 canopy_color : source_color = vec3(0.2, 0.28, 0.13);
uniform vec3 rock_color : source_color = vec3(0.36, 0.34, 0.31);
uniform vec3 water_color : source_color = vec3(0.1, 0.24, 0.31);
uniform vec3 sky_color : source_color = vec3(0.6, 0.7, 0.8);
// Middle of the mesh and its picture in the world.
uniform vec2 middle;
uniform vec2 hole_at;
uniform float hole_m = 10000.0;

const float LAND_M = 160000.0;
const float LOWER_M = 40.0;
const float SINK_M = 900.0;

varying vec3 world_at;
varying vec4 look;

void vertex() {
	float inside = smoothstep(hole_m, hole_m - 2500.0, distance(VERTEX.xz + middle, hole_at));
	VERTEX.y -= LOWER_M + SINK_M * inside;
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	look = COLOR;
}

void fragment() {
	vec2 at = world_at.xz;
	vec2 cover = texture(cover_map, (at - middle) / LAND_M + 0.5).rg;
	float coarse = texture(ground_detail, at.yx / 263.0).r;
	vec3 colour = texture(land_picture, at / picture_width).rgb;
	colour = mix(colour, meadow_color * (0.6 + 0.8 * coarse), smoothstep(0.3, 0.7, look.a));
	colour *= 0.78 + 0.5 * look.b;
	colour = mix(colour, canopy_color * (0.4 + 1.2 * coarse), smoothstep(0.35, 0.65, cover.g));
	colour = mix(colour, rock_color * (0.7 + 0.6 * coarse), smoothstep(0.3, 0.7, look.r));
	float patches = texture(ground_detail, at / 1900.0).r - 0.5 + 0.6 * (texture(ground_detail, at.yx / 700.0).r - 0.5);
	colour = mix(colour, vec3(0.80, 0.84, 0.90) * (0.65 + 0.5 * patches), smoothstep(0.35, 0.65, look.g + 1.5 * patches - 0.12));
	colour *= 1.175;
	// A river is narrower than a texel: it is drawn a little wider, so that it does not break up.
	float wet = (cover.r * 255.0 - 128.0) * 6.0;
	float glance = pow(1.0 - clamp(normalize(CAMERA_POSITION_WORLD - world_at).y, 0.0, 1.0), 4.0);
	colour = mix(colour, mix(water_color, sky_color, 0.65 * glance), smoothstep(-80.0, 0.0, wet));
	ALBEDO = colour * cloud_shade(world_at);
	ROUGHNESS = 1.0;
}
