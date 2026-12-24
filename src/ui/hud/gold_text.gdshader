// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Golden prompt of the mission HUD (M8-19): every line of the label is lighter at its top than at its foot.
shader_type canvas_item;

uniform float line_height = 40.0;
uniform vec3 top_tint = vec3(1.06, 1.06, 1.12);
uniform vec3 foot_tint = vec3(0.92, 0.84, 0.72);

varying float line_share;

void vertex() {
	line_share = VERTEX.y / max(line_height, 1.0);
}

void fragment() {
	COLOR.rgb *= mix(top_tint, foot_tint, smoothstep(0.2, 0.85, fract(line_share)));
}
