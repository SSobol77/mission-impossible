// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Trees and bushes of every map (M8-77): one card per tree that turns to the camera and shows the drawing that fits the
// height the camera looks from (tools/gen_trees.py). The normals of the drawing light the crown like a round body, thin
// leaves let the sun through, and gusts run over the woods. One material and one draw call for all kinds.
//
// Instance: foot and height (MODEL_MATRIX); custom data: kind (order of TreeLook.KINDS), tone 0..1, frost (above 0 snow,
// below 0 dry leaves), mirror (-1 or 1).
shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, specular_disabled;

uniform sampler2D albedo_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D light_atlas : filter_linear_mipmap, repeat_disable;
uniform float brightness : hint_range(0.2, 3.0) = 1.0;

const vec2 CELLS = vec2(8.0, 4.0);
const float FIRST_PLANT = 8.0;
// Frame of the drawings: width in tree heights, height of its middle (tools/gen_trees.py).
const vec2 TREE_FRAME = vec2(1.12, 0.5);
const vec2 PLANT_FRAME = vec2(1.32, 0.4);

varying vec2 lower_uv;
varying vec2 upper_uv;
varying flat vec4 look;
varying flat float between;
varying flat vec3 card_right;
varying flat vec3 card_up;
varying flat vec3 card_out;

void vertex() {
	float kind = floor(INSTANCE_CUSTOM.x + 0.5);
	float mirror = INSTANCE_CUSTOM.w < 0.0 ? -1.0 : 1.0;
	bool plant = kind >= FIRST_PLANT;
	vec2 frame = plant ? PLANT_FRAME : TREE_FRAME;
	vec3 foot = MODEL_MATRIX[3].xyz;
	float height = length(MODEL_MATRIX[1].xyz);
	vec3 middle = foot + vec3(0.0, height * frame.y, 0.0);
	// A parallel projection (map pictures) looks the same way everywhere.
	bool parallel = PROJECTION_MATRIX[3][3] > 0.5;
	vec3 to_eye = parallel ? INV_VIEW_MATRIX[2].xyz : normalize(INV_VIEW_MATRIX[3].xyz - middle);
	vec3 side = cross(vec3(0.0, 1.0, 0.0), to_eye);
	vec3 right = length(side) > 0.02 ? normalize(side) : INV_VIEW_MATRIX[0].xyz;
	vec3 up = cross(to_eye, right);

	// Trees change their drawing one after another, not all at once.
	float elevation = degrees(asin(clamp(to_eye.y, -1.0, 1.0))) + (INSTANCE_CUSTOM.y - 0.5) * 8.0;
	vec2 cell = vec2(kind, 0.0);
	vec2 step_up = vec2(0.0, 1.0);
	if (plant) {
		cell = vec2((kind - FIRST_PLANT) * 2.0, 3.0);
		step_up = vec2(1.0, 0.0);
		between = smoothstep(27.0, 39.0, elevation);
	} else if (elevation < 39.0) {
		between = smoothstep(16.0, 28.0, elevation);
	} else {
		cell.y = 1.0;
		between = smoothstep(50.0, 62.0, elevation);
	}
	vec2 in_cell = vec2(mirror > 0.0 ? UV.x : 1.0 - UV.x, UV.y);
	lower_uv = (cell + in_cell) / CELLS;
	upper_uv = (cell + step_up + in_cell) / CELLS;

	vec2 at = vec2(UV.x - 0.5, 0.5 - UV.y) * frame.x;
	float gust = sin(dot(foot.xz, vec2(0.021, 0.013)) - TIME * 1.1) + 0.5 * sin(TIME * 2.7 + INSTANCE_CUSTOM.y * 40.0);
	float high = max(at.y + 0.5, 0.0);
	at.x += gust * 0.011 * high * high;
	VERTEX = (VIEW_MATRIX * vec4(middle + (right * at.x + up * at.y) * height, 1.0)).xyz;
	card_right = (VIEW_MATRIX * vec4(right, 0.0)).xyz;
	card_up = (VIEW_MATRIX * vec4(up, 0.0)).xyz;
	card_out = (VIEW_MATRIX * vec4(to_eye, 0.0)).xyz;
	NORMAL = card_out;
	look = vec4(kind, INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.z, mirror);
}

void fragment() {
	vec4 leaf = texture(albedo_atlas, lower_uv);
	vec3 light = texture(light_atlas, between < 0.5 ? lower_uv : upper_uv).rgb;
	if (between > 0.0) {
		leaf = mix(leaf, texture(albedo_atlas, upper_uv), between);
	}
	vec2 flat_normal = (light.xy * 2.0 - 1.0) * vec2(look.w, 1.0);
	float towards = sqrt(max(1.0 - dot(flat_normal, flat_normal), 0.05));
	NORMAL = normalize(card_right * flat_normal.x + card_up * flat_normal.y + card_out * towards);

	vec3 colour = leaf.rgb * mix(vec3(0.78, 0.86, 0.80), vec3(1.20, 1.10, 0.98), look.y);
	float grey = dot(colour, vec3(0.3, 0.6, 0.1));
	colour = mix(colour, grey * vec3(1.42, 1.06, 0.56), max(-look.z, 0.0));
	// Snow lies on what faces the sky.
	float sky = dot(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	colour = mix(colour, vec3(0.80, 0.85, 0.91), max(look.z, 0.0) * smoothstep(0.1, 0.65, sky + leaf.g * 0.7));
	ALBEDO = colour * brightness;
	ROUGHNESS = 1.0;
	// How much sun shines through the leaves here.
	BACKLIGHT = vec3(light.b);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
}

void light() {
	float facing = clamp((dot(NORMAL, LIGHT) + 0.35) / 1.35, 0.0, 1.0);
	float through = pow(clamp(-dot(VIEW, LIGHT), 0.0, 1.0), 3.0) * BACKLIGHT.r * 0.7;
	DIFFUSE_LIGHT += (facing + through) * ATTENUATION * LIGHT_COLOR / PI;
}
