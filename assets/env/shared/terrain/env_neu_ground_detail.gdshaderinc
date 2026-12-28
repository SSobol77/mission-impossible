// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Structure of the ground shared by every terrain shader (M8-76): tussocks of grass, clods, gravel and weathered rock
// from two seamless textures (tools/gen_ground_detail.py), and the floor of the woods from the mask MapWoods paints.
// Every texture is read at two sizes, so there is something to see from 20 m and from 500 m and no pattern repeats.
// `ground_quality` (Quality tier 0..2) leaves out the close reading and the relief on
// the low tier and the relief close by on the medium tier.

global uniform sampler2D ground_detail : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D ground_relief : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D woods_mask : filter_linear, repeat_disable;
// x and z of the corner, 1 / width; 0 = a map without woods.
global uniform vec3 woods_place;
global uniform float ground_quality;

const float GROUND_NEAR_M = 27.0;
const float GROUND_FAR_M = 191.0;
const float GROUND_BROAD_M = 1730.0;

struct GroundLook {
	// Around 1: brightness of grass, soil and rock.
	float grass;
	float soil;
	float rock;
	// 0..1, mean 0.5: slow changes over hundreds of metres and over a kilometre.
	float drift;
	float broad;
	// Sideways lean of the normal (x, z) on soft ground and on rock.
	vec2 soft_lean;
	vec2 rock_lean;
};

vec2 ground_turned(vec2 p) {
	return vec2(0.81 * p.x - 0.58 * p.y, 0.58 * p.x + 0.81 * p.y);
}

GroundLook ground_look(vec2 at) {
	vec2 far_uv = ground_turned(at) / GROUND_FAR_M;
	vec4 far = texture(ground_detail, far_uv) * 2.0;
	GroundLook look;
	look.broad = texture(ground_detail, at / GROUND_BROAD_M).a;
	look.drift = far.a * 0.5;
	// Calm from afar, lively close by.
	look.grass = 0.45 + 0.55 * far.r;
	look.soil = 0.5 + 0.5 * far.g;
	look.rock = 0.2 + 0.8 * far.b;
	look.soft_lean = vec2(0.0);
	look.rock_lean = vec2(0.0);
	if (ground_quality > 0.5) {
		vec2 near_uv = at / GROUND_NEAR_M;
		vec4 near = texture(ground_detail, near_uv) * 2.0;
		look.grass *= 0.15 + 0.85 * near.r;
		look.soil *= 0.3 + 0.7 * near.g;
		look.rock *= 0.2 + 0.8 * near.b;
		vec4 large = (texture(ground_relief, far_uv) - 0.5) * 2.0;
		// Back from the turned axes.
		large = vec4(0.81 * large.x + 0.58 * large.y, 0.81 * large.y - 0.58 * large.x,
				0.81 * large.z + 0.58 * large.w, 0.81 * large.w - 0.58 * large.z);
		look.soft_lean = large.xy * 0.7;
		look.rock_lean = large.zw;
	}
	if (ground_quality > 1.5) {
		vec4 slope = (texture(ground_relief, at / GROUND_NEAR_M) - 0.5) * 2.0;
		look.soft_lean += slope.xy * 0.5;
		look.rock_lean += slope.zw * 0.7;
	}
	return look;
}

// Rock of a steep face, read from the side so that it is not drawn out into streaks.
float ground_cliff(vec3 p, vec3 n) {
	vec2 side = abs(n.x) > abs(n.z) ? p.zy : p.xy;
	float look = texture(ground_detail, side * vec2(1.0, 1.7) / 74.0).b * 2.0;
	if (ground_quality > 0.5) {
		look *= texture(ground_detail, side / 19.0).b * 2.0;
	}
	return look;
}

// 0 = open ground, 1 = under the trees.
float ground_shade(vec2 at) {
	vec2 uv = (at - woods_place.xy) * woods_place.z;
	return woods_place.z > 0.0 ? texture(woods_mask, uv).r : 0.0;
}

// Needles, old leaves and the shade of the crowns.
vec3 ground_wooded(vec3 colour, float shade, float soil) {
	return mix(colour, mix(colour * 0.25, vec3(0.030, 0.038, 0.015) * soil, 0.55), smoothstep(0.03, 0.62, shade));
}
