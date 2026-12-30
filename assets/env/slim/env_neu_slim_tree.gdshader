// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Slim version of env_neu_tree.gdshader (M8-82): one drawing per tree, lit as a whole. Same instance data.
shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, vertex_lighting, diffuse_lambert, specular_disabled;

#include "res://assets/env/sky/env_neu_cloud_shadow.gdshaderinc"

uniform sampler2D albedo_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float brightness : hint_range(0.2, 3.0) = 1.0;

const vec2 CELLS = vec2(8.0, 4.0);
const float FIRST_PLANT = 8.0;
const vec2 TREE_FRAME = vec2(1.12, 0.5);
const vec2 PLANT_FRAME = vec2(1.32, 0.4);

varying vec2 leaf_uv;
varying vec3 leaf_tone;

void vertex() {
	float kind = floor(INSTANCE_CUSTOM.x + 0.5);
	bool plant = kind >= FIRST_PLANT;
	vec2 frame = plant ? PLANT_FRAME : TREE_FRAME;
	float height = length(MODEL_MATRIX[1].xyz);
	vec3 middle = MODEL_MATRIX[3].xyz + vec3(0.0, height * frame.y, 0.0);
	bool parallel = PROJECTION_MATRIX[3][3] > 0.5;
	vec3 to_eye = parallel ? INV_VIEW_MATRIX[2].xyz : normalize(INV_VIEW_MATRIX[3].xyz - middle);
	vec3 side = cross(vec3(0.0, 1.0, 0.0), to_eye);
	vec3 right = length(side) > 0.02 ? normalize(side) : INV_VIEW_MATRIX[0].xyz;
	vec3 up = cross(to_eye, right);
	float elevation = degrees(asin(clamp(to_eye.y, -1.0, 1.0))) + (INSTANCE_CUSTOM.y - 0.5) * 8.0;
	vec2 cell = plant
		? vec2((kind - FIRST_PLANT) * 2.0 + step(33.0, elevation), 3.0)
		: vec2(kind, step(22.0, elevation) + step(56.0, elevation));
	leaf_uv = (cell + vec2(INSTANCE_CUSTOM.w > 0.0 ? UV.x : 1.0 - UV.x, UV.y)) / CELLS;
	vec2 at = vec2(UV.x - 0.5, 0.5 - UV.y) * frame.x;
	VERTEX = (VIEW_MATRIX * vec4(middle + (right * at.x + up * at.y) * height, 1.0)).xyz;
	// The crown is lit from above and a little from the side the camera sees.
	NORMAL = (VIEW_MATRIX * vec4(normalize(vec3(0.0, 1.0, 0.0) + 0.5 * to_eye), 0.0)).xyz;
	leaf_tone = mix(vec3(0.78, 0.86, 0.80), vec3(1.20, 1.10, 0.98), INSTANCE_CUSTOM.y) * brightness;
	leaf_tone = mix(leaf_tone, brightness * vec3(1.35, 0.90, 0.75), max(-INSTANCE_CUSTOM.z, 0.0));
	leaf_tone *= 1.0 + 1.6 * max(INSTANCE_CUSTOM.z, 0.0);
	leaf_tone *= cloud_shade(MODEL_MATRIX[3].xyz);
}

void fragment() {
	vec4 leaf = texture(albedo_atlas, leaf_uv);
	ALBEDO = leaf.rgb * leaf_tone;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
}
