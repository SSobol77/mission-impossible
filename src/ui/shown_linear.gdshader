// Shows the picture of a viewport with `use_hdr_2d`, whose values are linear, on a screen that is not (M8-50).
shader_type canvas_item;
render_mode blend_premul_alpha;

void fragment() {
	vec4 seen = texture(TEXTURE, UV);
	vec3 light = clamp(seen.rgb / max(seen.a, 0.001), vec3(0.0), vec3(1.0));
	light = mix(1.055 * pow(light, vec3(1.0 / 2.4)) - 0.055, light * 12.92, lessThan(light, vec3(0.0031308)));
	COLOR = vec4(light * seen.a, seen.a) * COLOR.a;
}
