// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Ground of the slim version (M8-82): the baked picture of the terrain (SlimGround), roughened close by, and the floor
// of the woods. Three texture reads and hardly any arithmetic.
global uniform sampler2D slim_ground : source_color, filter_linear_mipmap, repeat_disable;
global uniform sampler2D ground_detail : filter_linear_mipmap, repeat_enable;
global uniform sampler2D woods_mask : filter_linear, repeat_disable;
global uniform vec3 woods_place;

const float SLIM_WIDTH_M = 6400.0;
const float SLIM_DETAIL_M = 47.0;

vec3 slim_wooded(vec3 colour, vec2 at) {
	float shade = woods_place.z > 0.0 ? texture(woods_mask, (at - woods_place.xy) * woods_place.z).r : 0.0;
	return mix(colour, colour * 0.25 + vec3(0.016, 0.021, 0.008), shade);
}

vec3 slim_ground_colour(vec2 at) {
	vec3 colour = texture(slim_ground, at / SLIM_WIDTH_M + 0.5).rgb;
	colour *= 0.70 + 0.95 * texture(ground_detail, at / SLIM_DETAIL_M).r;
	return slim_wooded(colour, at);
}
