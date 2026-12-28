// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Smoke and fire that a damaged aircraft drags behind it (M8-66): one strip along the fuselage axis (+Z) that turns
// around that axis to face the camera. UV.y runs from the engine (0) to the end of the plume (1), UV.x across.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
// Metres.
uniform float plume_length = 40.0;
uniform float start_width = 0.9;
uniform float end_width = 4.5;
// Opacity of the smoke and length of the flames as a share of the plume, both from the damage.
uniform float density : hint_range(0.0, 1.0) = 0.0;
uniform float flames : hint_range(0.0, 1.0) = 0.0;
// 0 = steady light ("reduce flashes").
uniform float flicker : hint_range(0.0, 1.0) = 1.0;
uniform vec3 smoke_near : source_color = vec3(0.13, 0.12, 0.11);
uniform vec3 smoke_far : source_color = vec3(0.42, 0.41, 0.40);
uniform vec3 flame_core : source_color = vec3(1.0, 0.88, 0.45);
uniform vec3 flame_edge : source_color = vec3(1.0, 0.36, 0.05);

varying float facing;

void vertex() {
	float along = UV.y;
	vec3 axis = normalize(MODEL_MATRIX[2].xyz);
	vec3 centre = (MODEL_MATRIX * vec4(0.0, 0.0, along * plume_length, 1.0)).xyz;
	vec3 to_camera = CAMERA_POSITION_WORLD - centre;
	vec3 across = cross(axis, to_camera);
	float size = length(across);
	across = size > 0.001 ? across / size : normalize(MODEL_MATRIX[0].xyz);
	// Seen along its axis the strip would show its edge: it fades and leaves the picture to the particles.
	facing = smoothstep(0.06, 0.3, size / max(length(to_camera), 0.001));
	float width = mix(start_width, end_width, sqrt(along));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(centre + across * (UV.x - 0.5) * width * length(MODEL_MATRIX[0].xyz), 1.0)).xyz;
}

void fragment() {
	float along = UV.y;
	float metres = along * plume_length;
	// Two layers of noise that run backwards at different speeds; the plume swings more towards its end.
	float swing = (texture(noise, vec2(metres * 0.021 - TIME * 0.55, 0.37)).r - 0.5) * 0.55 * smoothstep(0.0, 0.5, along);
	float side = UV.x * 2.0 - 1.0 + swing;
	float coarse = texture(noise, vec2(metres * 0.045 - TIME * 1.1, side * 0.16 + 0.2)).r;
	float fine = texture(noise, vec2(metres * 0.13 - TIME * 2.3, side * 0.34 + 0.6)).r;
	float body = 1.0 - abs(side) * 1.18;
	float puffs = coarse * 0.65 + fine * 0.35;
	float smoke = smoothstep(0.28, 0.75, body + (puffs - 0.5) * 1.5);
	smoke *= density * smoothstep(0.0, 0.03, along) * pow(1.0 - along, 1.15);

	float tongue = along / max(flames, 0.001);
	float lick = texture(noise, vec2(metres * 0.19 - TIME * 3.1 * mix(0.35, 1.0, flicker), side * 0.42)).r;
	float fire = body * 1.25 - tongue + (lick - 0.45) * 1.3;
	fire = flames > 0.0 ? smoothstep(0.0, 0.45, fire) * smoothstep(0.0, 0.015, along) * step(along, flames * 1.4) : 0.0;
	vec3 burning = mix(flame_edge, flame_core, smoothstep(0.35, 1.0, fire * (1.2 - tongue * 0.6)));

	ALBEDO = mix(mix(smoke_near, smoke_far, sqrt(along)) * (0.8 + 0.5 * fine), burning, fire);
	ALPHA = clamp(max(smoke, fire * 0.95), 0.0, 1.0) * facing;
}
