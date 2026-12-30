// SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
// Keeps the cloud picture of this frame for the next one (M8-99): a picture cannot read itself.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D picture : filter_nearest, repeat_disable;

void fragment() {
	COLOR = texture(picture, UV);
}
