# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Soft shadow of a parked aircraft (M8-48), for a 3D view with a transparent background, where the floor is
## only a picture and cannot receive a real shadow. Two pictures of the model from below are taken once per
## model: the whole shape, and what is close to the floor. Works with every renderer.
class_name ParkedShadow
extends MeshInstance3D

const SHADER: Shader = preload("res://src/ui/mission/parked_shadow.gdshader")
const RESOLUTION: int = 256
## Free rim around the model, so that the blur does not end at the edge.
const RIM: float = 1.25
## Height over the floor, as a part of the model's reach, up to which a part counts as touching it.
const CONTACT_HEIGHT: float = 0.035
## Render layer of the shadow itself: the pictures must not see it.
const LAYER: int = 2

var _views: Array[SubViewport] = []
var _cameras: Array[Camera3D] = []


func _init() -> void:
	mesh = PlaneMesh.new()
	layers = LAYER
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = SHADER
	material_override = look
	for picture: StringName in [&"shape", &"contact"]:
		var view: SubViewport = SubViewport.new()
		view.size = Vector2i(RESOLUTION, RESOLUTION)
		view.transparent_bg = true
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var camera: Camera3D = Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.cull_mask = ~LAYER
		view.add_child(camera)
		add_child(view)
		_views.append(view)
		_cameras.append(camera)
		look.set_shader_parameter(picture, view.get_texture())


## Takes the pictures of the model whose points lie in `bounds` (space of the parent), standing on its lowest
## point. Call it after the model has been added.
func cast(bounds: AABB) -> void:
	var side: float = maxf(bounds.size.x, bounds.size.z) * RIM
	(mesh as PlaneMesh).size = Vector2.ONE * side
	position = Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	for i: int in _views.size():
		var camera: Camera3D = _cameras[i]
		# From below, with the picture's x and y along the plane's u and v.
		var pose: Transform3D = Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3.DOWN)
		camera.global_transform = global_transform * pose
		camera.size = side
		camera.near = 0.5
		camera.far = 1.0 + (bounds.size.y if i == 0 else side * CONTACT_HEIGHT)
		_views[i].render_target_update_mode = SubViewport.UPDATE_ONCE
