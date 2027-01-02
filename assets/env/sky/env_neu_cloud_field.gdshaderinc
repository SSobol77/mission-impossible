// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Where the clouds of the lower layer are (M8-99, docs/19-clouds-and-light.md). Shared by the ray march, the flat clouds
// and, in its simple form, by the shadows on the ground: all of them show the same clouds.

uniform sampler2D weather_map : filter_linear, repeat_enable;
uniform sampler3D shape_map : filter_linear, repeat_enable;
uniform float weather_width = 20000.0;
uniform float cloud_base = 700.0;
uniform float cloud_top = 1700.0;
// Share of the sky with clouds.
uniform float coverage : hint_range(0.0, 1.0) = 0.6;
// How far the wind has carried the clouds, metres.
uniform vec2 drift;

const float SHAPE_M = 2700.0;
const float CURL_M = 540.0;

// x = 0 outside a cloud to 1 in its middle, y = height of its top as a share of the layer.
vec2 cloud_column(vec2 at) {
	vec2 sky = textureLod(weather_map, (at - drift) / weather_width, 0.0).rg;
	float inside = clamp((sky.r - 1.0 + coverage) / 0.32, 0.0, 1.0);
	return vec2(inside, mix(0.42, 1.0, sky.g * sky.g) * (0.45 + 0.55 * inside));
}

// Density without the fine curls, 0 to 1.
float cloud_body(vec3 at, vec2 column) {
	float height = (at.y - cloud_base) / (cloud_top - cloud_base);
	float rise = height / column.y;
	if (column.x <= 0.0 || height <= 0.0 || rise >= 1.0) {
		return 0.0;
	}
	float billow = textureLod(shape_map, vec3(at.x - drift.x, at.y * 1.1, at.z - drift.y) / SHAPE_M, 0.0).r;
	// Flat below, round above.
	float profile = smoothstep(0.0, 0.10, height) * (1.0 - smoothstep(0.35, 1.0, rise));
	float whole = mix(0.12, 1.0, billow) * profile;
	float edge = mix(0.72, 0.24, sqrt(column.x));
	return clamp((whole - edge) / (1.0 - edge) * 2.6, 0.0, 1.0);
}

// The curls eat into the rim of the body. `near` = 1 close to the eye, 0 where nobody can see them.
float cloud_density(vec3 at, vec2 column, float near) {
	float body = cloud_body(at, column);
	if (body <= 0.0 || near <= 0.0) {
		return body;
	}
	vec3 place = vec3(at.x - drift.x, at.y, at.z - drift.y) / CURL_M;
	float curl = textureLod(shape_map, place, 0.0).g;
	float bite = 0.95 * near * (1.0 - body * body) * (1.0 - curl);
	return clamp((body - bite) / max(1.0 - bite, 0.05), 0.0, 1.0);
}
