// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Ground of the skirmish maps (M8-27): one colour texture of the whole map from above. Near the
// camera it is sharpened by its own structure repeated at a smaller scale (without its colour) and by the shared grass,
// soil and rock, chosen by the colour and the slope (M8-76).
shader_type spatial;
render_mode diffuse_burley, specular_disabled;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float brightness : hint_range(0.5, 3.0) = 1.0;
uniform float saturation : hint_range(0.0, 2.0) = 1.0;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.5;
// Copies of the texture across the map that supply the structure of rock and grass near the camera.
uniform float structure_copies : hint_range(2.0, 40.0) = 11.3;

#include "res://assets/env/shared/terrain/env_neu_ground_detail.gdshaderinc"

varying vec3 ground_position;
varying vec3 ground_normal;

void vertex() {
	ground_position = VERTEX;
	ground_normal = NORMAL;
}

void fragment() {
	vec3 colour = texture(albedo_map, UV).rgb * brightness;
	float grey = dot(colour, vec3(0.299, 0.587, 0.114));
	colour = mix(vec3(grey), colour, saturation);
	// Mirrored copies: neighbours share an edge, so no seam shows.
	vec2 close_uv = abs(fract(UV * structure_copies * 0.5) * 2.0 - 1.0);
	vec2 close_dx = dFdx(UV) * structure_copies;
	vec2 close_dy = dFdy(UV) * structure_copies;
	float structure = dot(textureGrad(albedo_map, close_uv, close_dx, close_dy).rgb, vec3(0.333));
	float around = dot(textureLod(albedo_map, close_uv, 6.0).rgb, vec3(0.333));
	float grain = clamp(structure / max(around, 0.02) - 1.0, -0.6, 0.8);
	colour *= 1.0 + grain * detail_strength;
	vec3 n = normalize(ground_normal);
	GroundLook look = ground_look(ground_position.xz);
	float green = smoothstep(0.0, 0.05, colour.g - max(colour.r, colour.b));
	float steep = 1.0 - smoothstep(0.72, 0.9, n.y);
	float close = mix(mix(look.soil, look.grass, green), mix(look.rock, ground_cliff(ground_position, n), steep), max(steep, 0.35 * (1.0 - green)));
	// Bright sand and limestone keep their drawing in full sun.
	colour *= min(mix(1.0, close, detail_strength), mix(1.6, 1.12, smoothstep(0.25, 0.6, grey)));
	colour *= mix(vec3(0.88, 0.94, 0.9), vec3(1.12, 1.06, 1.02), look.broad);
	ALBEDO = ground_wooded(colour, ground_shade(ground_position.xz), look.soil);
	vec2 lean = mix(look.soft_lean, look.rock_lean, steep) * detail_strength;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(lean.x, 0.0, lean.y, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
