// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Colour of the clouds from their light, the haze in front of them (M8-99) and the upper clouds from above (M8-100).

#include "res://assets/env/sky/env_neu_cloud_upper.gdshaderinc"

uniform vec3 sun_light = vec3(1.4, 1.3, 1.1);
// Light of the sky on top of a cloud and of the ground below it.
uniform vec3 sky_light = vec3(0.5, 0.65, 0.9);
uniform vec3 ground_light = vec3(0.2, 0.22, 0.2);
uniform vec3 haze_color = vec3(0.6, 0.74, 0.9);
uniform float haze_m = 15000.0;
uniform float upper_height = 5200.0;
uniform float upper_coverage = 0.35;

// The OpenGL renderer takes colours of a shader as they are shown, not as light.
vec3 as_shown(vec3 light) {
	return mix(light * 12.92, 1.055 * pow(max(light, 0.0031308), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, light));
}

// `lit` = sunlight as a share, `high` = 0 at the base of the layer, 1 at its top.
vec3 cloud_colour(float lit, float high) {
	vec3 around = mix(ground_light, sky_light, smoothstep(-0.1, 0.8, high)) * 0.44;
	return sun_light * 0.70 * lit + around;
}

vec3 cloud_in_haze(vec3 colour, float away) {
	float clear = exp(-pow(away / haze_m, 1.5));
	return mix(haze_color, colour, clear);
}

// The sheet from above, for a point of the ground or air `away` metres from the eye along `ray`. Uses the colours of
// `env_neu_cloud_light.gdshaderinc`; result colour (as light) and cover.
vec4 upper_from_above(sampler2D map, vec3 eye, vec3 ray, vec2 wind, float away) {
	float gap = eye.y - upper_height;
	if (gap <= 0.0 || ray.y >= -0.002) {
		return vec4(0.0);
	}
	float there = gap / -ray.y;
	if (there > away) {
		return vec4(0.0);
	}
	float veil = upper_body(map, eye.xz + ray.xz * there - wind, upper_coverage) * upper_apart(gap);
	vec3 colour = cloud_in_haze(cloud_colour(0.85, 1.0), there);
	return vec4(colour, (1.0 - exp(-1.9 * veil)) * 0.8 * exp(-pow(there / 45000.0, 2.0)));
}

// Inside the sheet: a mist as thick as the cloud at the place of the eye, over whatever is `away` metres off.
const float UPPER_MIST = 450.0;

vec4 upper_mist(sampler2D map, vec3 eye, vec2 wind, float away) {
	float inside = 1.0 - smoothstep(40.0, UPPER_MIST, abs(eye.y - upper_height));
	float veil = upper_body(map, eye.xz - wind, upper_coverage) * inside;
	return vec4(cloud_colour(0.7, 1.0), (1.0 - exp(-2.5 * veil)) * (1.0 - exp(-away / 400.0)) * 0.95);
}

// `over` in front of `under`; both as colour and cover.
vec4 cloud_over(vec4 over, vec4 under) {
	float cover = over.a + under.a * (1.0 - over.a);
	return vec4((over.rgb * over.a + under.rgb * under.a * (1.0 - over.a)) / max(cover, 0.0001), cover);
}
