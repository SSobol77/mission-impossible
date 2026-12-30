// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Shadow of the lower clouds on whatever stands under them (M8-99), from the same map that places the clouds. The
// values are global and 0 wherever no `CloudSky` runs: menus, phones, the full version.

global uniform sampler2D cloud_weather : filter_linear, repeat_enable;
// xy = drift in metres, z = coverage, w = how much of all light a thick cloud takes.
global uniform vec4 cloud_shadow;
// xy = how far a shadow moves aside per metre of height, z = height of the clouds, w = 1 / width of the map.
global uniform vec4 cloud_shadow_way;

vec3 cloud_shade(vec3 world) {
	if (cloud_shadow.w <= 0.0) {
		return vec3(1.0);
	}
	vec2 at = world.xz + cloud_shadow_way.xy * max(cloud_shadow_way.z - world.y, 0.0);
	float stands = textureLod(cloud_weather, (at - cloud_shadow.xy) * cloud_shadow_way.w, 0.0).r;
	float cover = smoothstep(0.02, 0.30, stands - 1.0 + cloud_shadow.z);
	cover *= 1.0 - smoothstep(cloud_shadow_way.z, cloud_shadow_way.z + 500.0, world.y);
	// What is left is the light of the sky: a little bluer.
	vec3 left = mix(vec3(1.0), vec3(0.88, 0.97, 1.16) * (1.0 - cloud_shadow.w), cover);
	// Colours of a surface are not light but what is shown (sRGB).
	return pow(left, vec3(1.0 / 2.2));
}
