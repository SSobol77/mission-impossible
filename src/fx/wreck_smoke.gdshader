// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Column of smoke with flames at its foot over a burnt-out vehicle (M8-69). One strip per instance of a MultiMesh: it
// leans with the wind and turns around its own axis to face the camera. UV.y runs from the top (0) to the ground (1).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
// Metres at instance scale 1.
uniform float height = 46.0;
uniform float foot_width = 2.6;
uniform float top_width = 14.0;
// Drift of the top, in metres of the world.
uniform vec2 wind = vec2(16.0, 7.0);
// 0 = steady light ("reduce flashes").
uniform float flicker : hint_range(0.0, 1.0) = 1.0;
uniform vec3 smoke_near : source_color = vec3(0.075, 0.07, 0.065);
uniform vec3 smoke_far : source_color = vec3(0.17, 0.165, 0.16);
uniform vec3 flame_core : source_color = vec3(1.0, 0.86, 0.42);
uniform vec3 flame_edge : source_color = vec3(1.0, 0.33, 0.04);

// Per instance: thickness of the smoke, height of the flames as a share of the column, phase of the noise.
varying flat vec3 fire_state;

void vertex() {
	float along = 1.0 - UV.y;
	float size = length(MODEL_MATRIX[1].xyz);
	fire_state = INSTANCE_CUSTOM.xyz;
	float reach = height * size * mix(0.55, 1.0, fire_state.x);
	vec3 drift = vec3(wind.x, 0.0, wind.y) * size;
	vec3 centre = MODEL_MATRIX[3].xyz + vec3(0.0, along * reach, 0.0) + drift * along * along;
	vec3 axis = normalize(vec3(0.0, reach, 0.0) + drift * 2.0 * along);
	vec3 across = cross(axis, CAMERA_POSITION_WORLD - centre);
	float span = length(across);
	across = span > 0.001 ? across / span : vec3(1.0, 0.0, 0.0);
	float width = mix(foot_width, top_width, sqrt(along)) * size;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(centre + across * (UV.x - 0.5) * width, 1.0)).xyz;
}

void fragment() {
	float along = 1.0 - UV.y;
	float phase = fire_state.z * 7.0;
	float swing = (texture(noise, vec2(along * 1.0 - TIME * 0.09, phase)).r - 0.5) * 0.7 * smoothstep(0.0, 0.5, along);
	float side = UV.x * 2.0 - 1.0 + swing;
	float coarse = texture(noise, vec2(along * 1.9 - TIME * 0.15 + phase, side * 0.17 + phase)).r;
	float fine = texture(noise, vec2(along * 5.2 - TIME * 0.32 + phase, side * 0.36 + 0.4)).r;
	float body = 1.0 - abs(side) * 1.15;
	float puffs = coarse * 0.65 + fine * 0.35;
	float smoke = smoothstep(0.2, 0.7, body + (puffs - 0.5) * 1.55);
	smoke *= fire_state.x * smoothstep(0.0, 0.05, along) * pow(1.0 - along, 0.6);

	float tongue = along / max(fire_state.y, 0.001);
	float lick = texture(noise, vec2(along * 8.0 - TIME * 1.8 * mix(0.3, 1.0, flicker) + phase, side * 0.4)).r;
	float fire = body * 1.3 - tongue + (lick - 0.45) * 1.3;
	fire = fire_state.y > 0.0 ? smoothstep(0.0, 0.4, fire) * step(along, fire_state.y * 1.4) : 0.0;
	vec3 burning = mix(flame_edge, flame_core, smoothstep(0.35, 1.0, fire * (1.2 - tongue * 0.6)));

	ALBEDO = mix(mix(smoke_near, smoke_far, along) * (0.75 + 0.6 * fine), burning, fire);
	ALPHA = clamp(max(smoke * 0.95, fire * 0.96), 0.0, 1.0);
}
