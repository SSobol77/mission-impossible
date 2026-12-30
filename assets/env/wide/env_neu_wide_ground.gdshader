// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// The generated land around a map in the slim version (M8-96, docs/18-wide-land.md). One seamless picture of the biome,
// the control picture of the chunk (R distance to the shore, G signed and B plain distance to a road, A wood) and the
// colours that WideChunk works out per vertex: rock, snow, slow change. Next to the authored map its own picture goes on
// for a while, so no edge shows.
shader_type spatial;
render_mode vertex_lighting, diffuse_lambert, specular_disabled;

#include "res://assets/env/sky/env_neu_cloud_shadow.gdshaderinc"

global uniform sampler2D ground_detail : filter_linear_mipmap, repeat_enable;

uniform sampler2D land_picture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D map_picture : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D control : filter_linear, repeat_disable;
uniform float control_side = 129.0;
uniform float picture_width = 3200.0;
// Width that `map_picture` shows, and how far behind the border of the map (3000 m) it fades out.
uniform float map_width = 6400.0;
uniform float map_fade = 180.0;
uniform float map_brightness = 1.0;
uniform float map_saturation = 1.0;
uniform vec3 meadow_color : source_color = vec3(0.36, 0.44, 0.2);
uniform vec3 canopy_color : source_color = vec3(0.2, 0.28, 0.13);
uniform vec3 rock_color : source_color = vec3(0.36, 0.34, 0.31);
uniform vec3 water_color : source_color = vec3(0.1, 0.24, 0.31);
uniform vec3 map_water_color : source_color = vec3(0.01, 0.05, 0.06);
uniform vec3 road_color : source_color = vec3(0.47, 0.41, 0.31);
uniform vec3 sky_color : source_color = vec3(0.6, 0.7, 0.8);

const float CHUNK_M = 2000.0;
const float MAP_HALF_M = 3000.0;
const float DETAIL_M = 47.0;

varying vec2 ground_at;
varying vec2 chunk_uv;
varying vec4 look;
varying vec4 slope;
varying vec3 world_at;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ground_at = world_at.xz;
	chunk_uv = (VERTEX.xz / CHUNK_M * (control_side - 1.0) + 0.5) / control_side;
	look = COLOR;
	slope = vec4(NORMAL, VERTEX.y);
}

void fragment() {
	vec4 cover = texture(control, chunk_uv);
	float grain = texture(ground_detail, ground_at / DETAIL_M).r;
	vec3 colour = texture(land_picture, ground_at / picture_width).rgb;
	vec2 out_of_map = max(abs(ground_at) - MAP_HALF_M, 0.0);
	float away = max(out_of_map.x, out_of_map.y);
	if (away < map_fade) {
		// Mirrored at the border, where the picture ends.
		vec2 at = sign(ground_at) * (abs(ground_at) - 2.0 * out_of_map - step(0.001, out_of_map) * 10.0);
		vec3 there = texture(map_picture, at / map_width + 0.5).rgb * map_brightness;
		there = mix(vec3(dot(there, vec3(0.299, 0.587, 0.114))), there, map_saturation);
		colour = mix(there, colour, smoothstep(0.25, 0.85, away / map_fade + 0.5 * (grain - 0.5)));
	}
	float coarse = texture(ground_detail, ground_at.yx / 263.0).r;
	colour = mix(colour, meadow_color * (0.6 + 0.8 * coarse), smoothstep(0.3, 0.7, look.a + 0.6 * (coarse - 0.5)));
	colour *= 0.78 + 0.5 * look.b;
	colour = mix(colour, canopy_color * (0.4 + 1.2 * coarse), smoothstep(0.35, 0.65, cover.a + 0.35 * (coarse - 0.5)));
	float strata = texture(ground_detail, vec2((ground_at.x + ground_at.y) / 900.0, slope.w / 70.0)).r;
	colour = mix(colour, rock_color * (0.45 + 0.6 * coarse + 0.5 * strata), smoothstep(0.3, 0.7, look.r + 0.9 * (coarse - 0.5)));
	// From high up the fine grain is gone: broad patches break the edge of the snow and give it relief.
	float high = smoothstep(3000.0, 9000.0, CAMERA_POSITION_WORLD.y - world_at.y);
	float patches = texture(ground_detail, ground_at / 1900.0).r - 0.5 + 0.6 * (texture(ground_detail, ground_at.yx / 700.0).r - 0.5);
	float snow = look.g + 0.5 * (grain - 0.5) + high * (1.5 * patches - 0.12);
	colour = mix(colour, vec3(0.80, 0.84, 0.90) * (1.0 - high * (0.35 - 0.5 * patches)), smoothstep(0.35, 0.65, snow));
	colour *= 0.70 + 0.95 * grain;
	float road = abs(cover.g * 255.0 - 128.0) + step(CHUNK_M / (control_side - 1.0), cover.b * 255.0) * 100.0;
	colour = mix(road_color * (0.75 + 0.5 * grain), colour, smoothstep(3.2, 5.0, road));
	float wet = cover.r * 255.0 - 128.0;
	if (wet > -6.0) {
		vec3 bank = mix(vec3(0.42, 0.37, 0.27), colour, 0.35);
		vec3 deep = mix(map_water_color, water_color, smoothstep(0.0, 1500.0, away));
		float wave = texture(ground_detail, ground_at / 83.0 + TIME * vec2(0.012, 0.008)).r;
		wave += texture(ground_detail, ground_at / 31.0 - TIME * vec2(0.017, 0.021)).r - 1.0;
		vec3 water = mix(deep * 1.35 + vec3(0.01, 0.02, 0.015), deep, smoothstep(0.0, 26.0, wet));
		water *= 1.0 + 0.35 * wave;
		float glance = pow(1.0 - clamp(dot(normalize(VIEW), normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz)), 0.0, 1.0), 4.0);
		water = mix(water, sky_color, 0.65 * glance);
		// Water on a slope is a waterfall.
		float falling = smoothstep(0.985, 0.86, slope.y) * smoothstep(200.0, 600.0, away);
		vec2 across = normalize(slope.zx * vec2(-1.0, 1.0) + vec2(0.0001));
		float streak = texture(ground_detail, vec2(dot(ground_at, across) / 13.0, slope.w / 90.0 + TIME * 0.35)).r;
		water = mix(water, vec3(0.62, 0.70, 0.74) * (0.65 + 0.7 * streak), falling);
		colour = mix(mix(colour, bank, smoothstep(-6.0, -1.0, wet)), water, smoothstep(-0.6, 0.6, wet));
		// The sun on the waves, where no cloud stands before it.
		vec3 sun = normalize(vec3(cloud_shadow_way.x, 1.0, cloud_shadow_way.y));
		vec3 eye = normalize(CAMERA_POSITION_WORLD - world_at);
		vec3 ripple = normalize(vec3(0.05 * wave, 1.0, 0.05 * (grain - 0.5)));
		float glint = pow(max(dot(reflect(-eye, ripple), sun), 0.0), 140.0) * step(0.001, cloud_shadow_way.w);
		float open_sky = smoothstep(0.75, 1.0, cloud_shade(world_at).g);
		EMISSION = vec3(1.0, 0.95, 0.85) * glint * open_sky * (1.0 - falling) * smoothstep(-0.6, 0.6, wet);
	}
	ALBEDO = colour * cloud_shade(world_at);
	ROUGHNESS = 1.0;
}
