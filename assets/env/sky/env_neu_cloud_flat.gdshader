// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// The lower clouds for old graphics cards (M8-99): one sheet, drawn straight into the scene, with the same places as the
// volumetric ones. Near the sheet it turns into a veil, so that an aircraft can cross it.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "res://assets/env/sky/env_neu_cloud_light.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D weather_map : filter_linear, repeat_enable;
uniform float weather_width = 20000.0;
uniform float cloud_base = 700.0;
uniform float cloud_top = 1700.0;
uniform float coverage = 0.6;
uniform vec2 drift;
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform float view_m = 26000.0;

float cover_at(vec2 at) {
	vec2 sky = (at - drift) / weather_width;
	float fine = textureLod(weather_map, sky * 7.3, 0.0).g - 0.5;
	return textureLod(weather_map, sky, 0.0).r - 1.0 + coverage + 0.28 * fine;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec4 far_point = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.0, 1.0);
	vec3 sight = normalize(far_point.xyz / far_point.w);
	vec3 ray = normalize((INV_VIEW_MATRIX * vec4(sight, 0.0)).xyz);
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 point = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
	bool open_sky = depth <= 0.0 || depth >= 1.0;
	float seen_m = open_sky ? 1000000.0 : length(point.xyz / point.w);
	vec4 cloud = vec4(0.0);
	float sheet = mix(cloud_base, cloud_top, 0.3);
	float over = CAMERA_POSITION_WORLD.y - sheet;
	float away = -over / (abs(ray.y) < 0.0005 ? 0.0005 : ray.y);
	if (away > 0.0 && away < min(view_m, seen_m)) {
		vec2 at = CAMERA_POSITION_WORLD.xz + ray.xz * away;
		float cover = cover_at(at);
		float solid = smoothstep(0.0, 0.16, cover);
		// Thicker towards the sun means shade here.
		float towards = cover_at(at + normalize(to_sun.xz + vec2(0.0001)) * 170.0);
		float thick = clamp(cover * 1.6, 0.0, 1.0);
		float lit = over > 0.0 ? clamp(0.72 + 1.6 * (cover - towards), 0.35, 1.15) : mix(0.75, 0.12, thick);
		cloud.rgb = cloud_in_haze(cloud_colour(lit, over > 0.0 ? 0.9 : 0.35 - 0.3 * thick), away);
		cloud.a = solid * mix(0.55, 0.96, thick) * smoothstep(20.0, 500.0, away) * smoothstep(1.0, 0.8, away / view_m);
	}
	if (CAMERA_POSITION_WORLD.y > upper_height - UPPER_MIST) {
		cloud = cloud_over(upper_from_above(weather_map, CAMERA_POSITION_WORLD, ray, drift, seen_m), cloud);
		cloud = cloud_over(upper_mist(weather_map, CAMERA_POSITION_WORLD, drift, seen_m), cloud);
	}
	if (cloud.a < 0.004) {
		discard;
	}
	ALBEDO = as_shown(cloud.rgb);
	ALPHA = cloud.a;
}
