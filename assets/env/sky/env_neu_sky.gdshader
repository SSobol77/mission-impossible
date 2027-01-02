// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Sky of the slim version (M8-99, docs/19-clouds-and-light.md). What is seen: air that is deep blue above and pale at the
// horizon by the length of the way through it, the sun with its glow, and the thin upper clouds. What lights the scene
// (the radiance map): the same sky above and, from below, the light that the ground or the sea of clouds sends back.
shader_type sky;

#include "res://assets/env/sky/env_neu_cloud_upper.gdshaderinc"

uniform sampler2D weather_map : filter_linear, repeat_enable;
uniform vec3 top_color = vec3(0.09, 0.25, 0.56);
uniform vec3 haze_color = vec3(0.6, 0.74, 0.9);
uniform vec3 sun_light = vec3(1.4, 1.3, 1.1);
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 ambient_light = vec3(0.4, 0.5, 0.65);
uniform vec3 bounce_light = vec3(0.2, 0.2, 0.16);
uniform float upper_coverage = 0.35;
uniform float upper_height = 5200.0;
// Height of the eye (m) and way of the upper clouds (m) less the place of the eye: who flies on comes closer to them. Global, so that they change in every frame without working out
// the radiance map anew.
global uniform vec3 sky_eye;

// The OpenGL renderer takes colours of a shader as they are shown, not as light.
vec3 as_shown(vec3 light) {
	return mix(light * 12.92, 1.055 * pow(max(light, 0.0031308), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, light));
}

float glow(float cosine, float g) {
	float d = 1.0 + g * g - 2.0 * g * cosine;
	return (1.0 - g * g) / (d * sqrt(d));
}

void sky() {
	float eye_height = sky_eye.x;
	vec2 upper_drift = sky_eye.yz;
	float up = EYEDIR.y;
	if (AT_CUBEMAP_PASS) {
		vec3 above = ambient_light * 1.15 * mix(vec3(1.15), vec3(0.88, 0.96, 1.12), clamp(up, 0.0, 1.0));
		COLOR = as_shown(mix(bounce_light, above, smoothstep(-0.22, 0.22, up)));
	} else {
		// Relative way through the air: 1 upwards, about 12 at the horizon. High up less of it is left.
		float height = max(up, 0.0);
		float way = 1.0 / (height + 0.035 * exp(-9.0 * height)) - 1.0;
		float thin = exp(-eye_height / 9000.0);
		// High up the pale air at the horizon thins out slowly.
		float dome = mix(1.0 - exp(-height / 0.055), smoothstep(0.0, 0.03, up), smoothstep(0.55, 0.9, thin));
		vec3 clear = exp(-vec3(0.20, 0.130, 0.072) * way * thin);
		vec3 colour = mix(haze_color, top_color * mix(0.55, 1.0, thin), clear * dome);
		float cosine = dot(EYEDIR, to_sun);
		colour += sun_light * (0.004 * glow(cosine, 0.76) + 0.0009 * glow(cosine, 0.96)) * smoothstep(-0.05, 0.05, up);
		if (up > 0.0 && upper_height > eye_height) {
			vec2 at = EYEDIR.xz / up * (upper_height - eye_height);
			float veil = upper_body(weather_map, at - upper_drift, upper_coverage) * upper_apart(upper_height - eye_height);
			if (veil > 0.002) {
				float shade = upper_body(weather_map, at - upper_drift + to_sun.xz / max(to_sun.y, 0.2) * 260.0, upper_coverage);
				float lit = 0.62 * exp(-1.5 * shade) + 0.3 + 0.022 * glow(cosine, 0.7);
				vec3 cloud = sun_light * lit + mix(haze_color, top_color, 0.35) * 0.5;
				float far = exp(-pow(length(at) / 30000.0, 1.4)) * smoothstep(0.0, 0.03, up);
				colour = mix(colour, cloud, (1.0 - exp(-1.9 * veil)) * far * 0.9);
			}
		}
		colour += sun_light * 14.0 * smoothstep(0.99985, 0.99992, cosine);
		COLOR = as_shown(colour);
	}
}
