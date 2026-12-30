// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Colour of the lower clouds from their light, and the haze in front of them (M8-99).

uniform vec3 sun_light = vec3(1.4, 1.3, 1.1);
// Light of the sky on top of a cloud and of the ground below it.
uniform vec3 sky_light = vec3(0.5, 0.65, 0.9);
uniform vec3 ground_light = vec3(0.2, 0.22, 0.2);
uniform vec3 haze_color = vec3(0.6, 0.74, 0.9);
uniform float haze_m = 15000.0;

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
