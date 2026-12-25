// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Ground of the skirmish maps (M8-27): one colour texture of the whole map from above, sharpened near the
// camera by its own structure repeated at a smaller scale (without its colour) and by procedural fine grain.
shader_type spatial;
render_mode diffuse_burley, specular_disabled;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float brightness : hint_range(0.5, 3.0) = 1.0;
uniform float saturation : hint_range(0.0, 2.0) = 1.0;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.5;
uniform float fine_scale_m : hint_range(0.5, 20.0) = 2.6;
// Copies of the texture across the map that supply the structure of rock and grass near the camera.
uniform float structure_copies : hint_range(2.0, 40.0) = 11.3;
uniform float fine_range_m : hint_range(50.0, 2000.0) = 420.0;

varying vec3 ground_position;

void vertex() {
	ground_position = VERTEX;
}

float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), t.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0)), t.x), t.y);
}

void fragment() {
	vec3 colour = texture(albedo_map, UV).rgb * brightness;
	float grey = dot(colour, vec3(0.299, 0.587, 0.114));
	colour = mix(vec3(grey), colour, saturation);
	float near = clamp(1.0 + VERTEX.z / fine_range_m, 0.0, 1.0);
	// Mirrored copies: neighbours share an edge, so no seam shows.
	vec2 close_uv = abs(fract(UV * structure_copies * 0.5) * 2.0 - 1.0);
	vec2 close_dx = dFdx(UV) * structure_copies;
	vec2 close_dy = dFdy(UV) * structure_copies;
	float structure = dot(textureGrad(albedo_map, close_uv, close_dx, close_dy).rgb, vec3(0.333));
	float around = dot(textureLod(albedo_map, close_uv, 6.0).rgb, vec3(0.333));
	float grain = clamp(structure / max(around, 0.02) - 1.0, -0.6, 0.8);
	grain += (noise2(ground_position.xz / fine_scale_m + 31.7) - 0.5) * near;
	ALBEDO = colour * (1.0 + grain * detail_strength);
	ROUGHNESS = 1.0;
}
