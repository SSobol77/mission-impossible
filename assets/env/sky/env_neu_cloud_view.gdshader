// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Puts the marched clouds into the scene (M8-99): in front of what is farther away, behind what is nearer, and partly
// over an aircraft that is inside a cloud.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "res://assets/env/sky/env_neu_cloud_light.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D cloud_picture : filter_linear, repeat_disable;
uniform float cloud_base = 700.0;
uniform float cloud_top = 1700.0;
uniform sampler2D weather_map : filter_linear, repeat_enable;
uniform vec2 drift;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec4 seen = texture(cloud_picture, SCREEN_UV);
	bool is_high = CAMERA_POSITION_WORLD.y > upper_height - UPPER_MIST;
	if (seen.a < 0.003 && !is_high) {
		discard;
	}
	seen.a = max(seen.a, 0.0001);
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 point = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
	vec3 place = point.xyz / point.w;
	float begin = seen.g / seen.a * 1000.0;
	float middle = seen.b / seen.a * 1000.0;
	float share = 1.0;
	bool open_sky = depth <= 0.0 || depth >= 1.0;
	if (!open_sky) {
		// The pilot sees the own aircraft in the thickest cloud: 60 m, although such a cloud ends the view after 20 m.
		share = 1.0 - exp(-1.6 * max(length(place) - begin, 0.0) / max(middle - begin, 60.0));
	}
	vec4 far_point = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.0, 1.0);
	vec3 ray = normalize((INV_VIEW_MATRIX * vec4(normalize(far_point.xyz / far_point.w), 0.0)).xyz);
	float high = (CAMERA_POSITION_WORLD.y + ray.y * middle - cloud_base) / (cloud_top - cloud_base);
	vec4 cloud = vec4(cloud_in_haze(cloud_colour(seen.r / seen.a, high), middle), clamp(seen.a * share, 0.0, 1.0));
	if (is_high) {
		float away = open_sky ? 1000000.0 : length(place);
		cloud = cloud_over(upper_from_above(weather_map, CAMERA_POSITION_WORLD, ray, drift, away), cloud);
		cloud = cloud_over(upper_mist(weather_map, CAMERA_POSITION_WORLD, drift, away), cloud);
	}
	ALBEDO = as_shown(cloud.rgb);
	ALPHA = cloud.a;
}
