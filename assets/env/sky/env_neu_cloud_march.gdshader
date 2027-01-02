// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Ray march through the lower cloud layer (M8-99, docs/19-clouds-and-light.md), in a small picture of its own.
// Result, everything already multiplied by the cover: R sunlight that reaches the eye, G distance at which the cloud
// begins, B its mean distance (kilometres), A cover. `env_neu_cloud_view.gdshader` puts it into the scene.
//
// Each frame shifts the samples along the ray; `last_picture`, moved to where the camera looks now, joins the frames.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://assets/env/sky/env_neu_cloud_field.gdshaderinc"

uniform sampler2D last_picture : filter_linear, repeat_disable;
uniform mat4 view_to_world;
uniform mat4 last_world_to_clip;
// Tangent of half the view angle, horizontal and vertical.
uniform vec2 half_view = vec2(1.0, 0.6);
uniform vec3 eye;
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform int max_steps = 90;
uniform int sun_steps = 5;
uniform float view_m = 26000.0;
uniform float frame_shift;
uniform float keep_last = 0.0;

// Light that one metre of the densest cloud takes away.
const float THICKNESS = 0.055;
// Steps between the clouds are this many times wider.
const float STRIDE = 4.0;

float phase(float cosine, float g) {
	float d = 1.0 + g * g - 2.0 * g * cosine;
	return (1.0 - g * g) / (4.0 * PI * d * sqrt(d));
}

// Optical depth from a point towards the sun; the steps grow, the last one stands for the rest of the way.
float depth_to_sun(vec3 at) {
	float total = 0.0;
	float step_m = 34.0;
	float gone = 0.0;
	for (int i = 0; i < sun_steps; i++) {
		vec3 there = at + to_sun * (gone + step_m * 0.5);
		total += cloud_body(there, cloud_column(there.xz)) * step_m;
		gone += step_m;
		step_m *= 1.9;
	}
	return total * THICKNESS;
}

// Light scattered once goes on almost straight; every further time it is weaker, sees less of the cloud and comes from
// all sides. Three such orders stand for all of them.
float sun_through(float depth, float cosine) {
	float light = 0.0;
	float weight = 1.0;
	float see = 1.0;
	float straight = 1.0;
	for (int i = 0; i < 3; i++) {
		float p = mix(phase(cosine, 0.78 * straight), phase(cosine, -0.25 * straight), 0.45);
		light += weight * exp(-depth * see) * p;
		weight *= 0.55;
		see *= 0.22;
		straight *= 0.45;
	}
	return light * 4.0 * PI;
}

void fragment() {
	vec2 screen = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	vec3 ray = normalize((view_to_world * vec4(screen * half_view, -1.0, 0.0)).xyz);
	float slope = abs(ray.y) < 0.0005 ? 0.0005 : ray.y;
	float a = (cloud_base - eye.y) / slope;
	float b = (cloud_top - eye.y) / slope;
	float from = max(min(a, b), 0.0);
	float to = min(max(a, b), view_m);
	vec4 seen = vec4(0.0);
	if (from < to) {
		float cosine = dot(ray, to_sun);
		// Interleaved gradient noise, another one in every frame.
		float shift = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))) + frame_shift);
		float clear = 1.0;
		float sunlit = 0.0;
		float begin = -1.0;
		float middle = 0.0;
		float gone = from;
		float step_m = max(16.0, gone * 0.018);
		gone += step_m * shift;
		bool strode = false;
		for (int i = 0; i < max_steps; i++) {
			if (gone > to || clear < 0.015) {
				break;
			}
			vec3 at = eye + ray * gone;
			step_m = max(16.0, gone * 0.018);
			vec2 column = cloud_column(at.xz);
			if (column.x <= 0.0 || at.y > cloud_base + (cloud_top - cloud_base) * column.y) {
				gone += step_m * STRIDE;
				strode = true;
				continue;
			}
			if (strode) {
				// The cloud began somewhere in the last wide step.
				strode = false;
				gone -= step_m * (STRIDE - 1.0) * 0.9;
				continue;
			}
			float density = cloud_density(at, column, 1.0 - smoothstep(3500.0, 9000.0, gone));
			if (density > 0.004) {
				if (begin < 0.0) {
					begin = gone;
				}
				float through = exp(-density * THICKNESS * step_m);
				float taken = clear * (1.0 - through);
				// Little light has gathered yet in the thin rim that looks away from the sun.
				float powder = mix(1.0 - 0.75 * exp(-density * 7.0), 1.0, 0.5 + 0.5 * cosine);
				sunlit += taken * sun_through(depth_to_sun(at), cosine) * powder;
				middle += taken * gone;
				clear *= through;
			}
			gone += step_m;
		}
		float cover = (1.0 - clear) * smoothstep(1.0, 0.8, from / view_m);
		if (cover > 0.001) {
			seen = vec4(sunlit * cover / (1.0 - clear), begin * cover / 1000.0, middle / 1000.0 * cover / (1.0 - clear), cover);
		}
	}
	if (keep_last > 0.0) {
		float away = seen.a > 0.001 ? seen.b / seen.a * 1000.0 : max(from, 8000.0);
		vec4 clip = last_world_to_clip * vec4(eye + ray * away, 1.0);
		vec2 there = clip.xy / clip.w * vec2(0.5, -0.5) + 0.5;
		if (clip.w > 0.0 && all(greaterThan(there, vec2(0.0))) && all(lessThan(there, vec2(1.0)))) {
			seen = mix(seen, texture(last_picture, there), keep_last);
		}
	}
	COLOR = seen;
}
