// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Biome ground material (M7-01, M8-76): four splat layers chosen procedurally from the terrain itself and drawn with
// the shared structure of grass, soil and rock, so one shader serves every Act II-IV biome on both renderers.
//   base  - flat ground
//   patch - noise-driven patches on flat ground (dry grass, dune scrub, alpine meadow)
//   slope - steep faces (normal.y below slope_start), optional horizontal strata bands
//   cap   - above (cap_mode 1: snow, upland grass) or below (cap_mode -1: wet sand) cap_height_m
// Below sea_level_m the surface is drawn as water (env_neu_water.gdshaderinc).
// All positions are model metres; map chunks share one absolute origin.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://assets/env/shared/water/env_neu_water.gdshaderinc"
#include "res://assets/env/shared/terrain/env_neu_ground_detail.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.4, 0.36, 0.3);
uniform vec3 patch_color : source_color = vec3(0.4, 0.42, 0.27);
uniform vec3 slope_color : source_color = vec3(0.3, 0.29, 0.28);
uniform vec3 cap_color : source_color = vec3(0.88, 0.92, 0.95);
// Roughness of base, patch, slope and cap.
uniform vec4 layer_roughness = vec4(0.92, 0.92, 0.86, 0.7);
uniform float patch_scale_m : hint_range(5.0, 500.0) = 70.0;
uniform float patch_cover : hint_range(0.0, 1.0) = 0.4;
uniform float slope_start : hint_range(0.0, 1.0) = 0.9;
uniform float slope_full : hint_range(0.0, 1.0) = 0.7;
uniform float strata_m : hint_range(0.0, 50.0) = 0.0;
uniform int cap_mode : hint_range(-1, 1) = 0;
uniform float cap_height_m = 100.0;
uniform float cap_blend_m : hint_range(0.1, 100.0) = 10.0;
uniform float cap_min_normal_y : hint_range(0.0, 1.0) = 0.0;
uniform float sea_level_m = -1000.0;
uniform vec3 sea_shallow : source_color = vec3(0.16, 0.33, 0.38);
uniform vec3 sea_deep : source_color = vec3(0.05, 0.13, 0.2);
uniform float sea_depth_m : hint_range(0.5, 50.0) = 6.0;
// 0 = a calm lake, 1 = the open sea with white caps.
uniform float sea_swell : hint_range(0.0, 1.0) = 0.8;
uniform float macro_strength : hint_range(0.0, 1.0) = 0.2;
// Quality hook: 0 draws flat layer colours only (no noise breakup, no waves).
uniform float detail_strength : hint_range(0.0, 1.0) = 1.0;

varying vec3 ground_position;
varying vec3 ground_normal;

void vertex() {
	ground_position = VERTEX;
	ground_normal = NORMAL;
}

void fragment() {
	vec3 p = ground_position;
	vec3 n = normalize(ground_normal);
	float detail = detail_strength;

	GroundLook look = ground_look(p.xz);
	float grass = mix(1.0, look.grass, detail);
	float soil = mix(1.0, look.soil, detail);

	// Layer 1 -> 2: patches on any ground; tussocks and clods make their edge ragged.
	// The wide reading shifts the narrow one, so that the tile of the texture does not show from above.
	float wide = texture(ground_detail, ground_turned(p.xz) / (patch_scale_m * 31.0)).a;
	float narrow = texture(ground_detail, p.xz / (patch_scale_m * 7.0) + vec2(wide, look.broad) * 2.6).a;
	float patch_noise = mix(0.5, 0.5 + (narrow - 0.5) * 0.7 + (wide + look.broad - 1.0) * 0.55, detail);
	float ragged = (grass - soil) * 0.16;
	float w_patch = smoothstep(1.0 - patch_cover - 0.1, 1.0 - patch_cover + 0.1, patch_noise + ragged);
	// Soil from damp to dry, grass from fresh to burnt.
	vec3 earth = base_color * mix(vec3(0.70, 0.67, 0.65), vec3(1.0, 0.96, 0.89), look.drift);
	vec3 turf = patch_color * mix(vec3(0.50, 0.74, 0.40), vec3(0.90, 0.94, 0.62), clamp(look.broad * 1.6 - 0.3, 0.0, 1.0));
	vec3 color = mix(earth * soil, turf * grass, w_patch);
	float rough = mix(layer_roughness.x, layer_roughness.y, w_patch);
	vec2 lean = look.soft_lean;

	// Layer 3: slope, with optional strata bands that wander a little.
	float jitter = (soil - 1.0) * 0.07 + (look.drift - 0.5) * 0.16 * detail;
	float w_slope = 1.0 - smoothstep(slope_full, slope_start, n.y + jitter);
	if (w_slope > 0.001) {
		float cliff = mix(1.0, mix(look.rock, ground_cliff(p, n), smoothstep(0.92, 0.7, n.y)), detail);
		vec3 rock = slope_color * (0.1 + 0.9 * cliff) * mix(vec3(0.86, 0.9, 0.96), vec3(1.12, 1.03, 0.92), look.drift);
		if (strata_m > 0.0) {
			float band = fract(p.y / strata_m + 0.9 * look.drift + 0.12 * cliff);
			rock *= mix(1.0, mix(0.7, 1.12, smoothstep(0.1, 0.5, band) - 0.5 * smoothstep(0.8, 1.0, band)), detail);
		}
		color = mix(color, rock, w_slope);
		rough = mix(rough, layer_roughness.z, w_slope);
		lean = mix(lean, look.rock_lean, w_slope);
	}

	// Layer 4: cap above or below a height line, ragged by noise, only on flat enough ground.
	if (cap_mode != 0) {
		float edge = (p.y - cap_height_m) * float(cap_mode) + (look.drift - 0.5 + ragged) * cap_blend_m * 1.6 * detail;
		float w_cap = smoothstep(-0.5 * cap_blend_m, 0.5 * cap_blend_m, edge);
		w_cap *= smoothstep(cap_min_normal_y - 0.06, cap_min_normal_y + 0.06, n.y + (look.rock - 1.0) * 0.1 * detail);
		color = mix(color, cap_color * mix(1.0, grass, 0.45 * smoothstep(0.75, 0.45, cap_color.r)), w_cap);
		rough = mix(rough, layer_roughness.w, w_cap);
	}

	// Large-scale brightness drift against tiling monotony.
	color *= 1.0 + (look.broad - 0.5) * 2.0 * macro_strength * detail;
	color = ground_wooded(color, ground_shade(p.xz) * detail, soil);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(lean.x, 0.0, lean.y, 0.0)).xyz * detail);

	// Water below the sea line: depth tint, wave normal, foam where it is shallowest.
	float depth = sea_level_m - p.y;
	if (depth > -0.05) {
		float px = max(0.0001, length(fwidth(p.xz)) * 0.5);
		vec3 wave_normal;
		// The bottom falls gently: a metre of depth is about seven metres from the shore.
		vec4 water = water_look(p.xz, vec2(0.86, 0.51), max(depth, 0.0) * 7.0, clamp(depth / sea_depth_m, 0.0, 1.0), sea_swell,
				sea_shallow, sea_deep, TIME * detail, px, wave_normal);
		float w_water = smoothstep(-0.05, 0.1, depth);
		color = mix(color, water.rgb, w_water);
		rough = mix(rough, water.a, w_water);
		wave_normal = normalize(mix(vec3(0.0, 1.0, 0.0), wave_normal, detail));
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(wave_normal, 0.0)).xyz, w_water));
	}

	ALBEDO = color;
	ROUGHNESS = rough;
	METALLIC = 0.0;
}
