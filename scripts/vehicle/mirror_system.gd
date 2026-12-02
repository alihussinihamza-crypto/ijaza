class_name MirrorSystem
extends Node
## المرايا الثلاث: كل مرآة كاميرا صغيرة تنظر خلف السيارة وترسم في لوحة منخفضة الدقة.
## للحفاظ على الأداء تُحدَّث مرآة واحدة فقط في كل إطار بالتناوب، وتتوقف المرايا المخفية.

enum Mirror { LEFT, CENTER, RIGHT }

const SIZES := {
	Mirror.LEFT: Vector2i(176, 120),
	Mirror.CENTER: Vector2i(352, 104),
	Mirror.RIGHT: Vector2i(176, 120),
}
const FOVS := {Mirror.LEFT: 24.0, Mirror.CENTER: 20.0, Mirror.RIGHT: 24.0}
const OUTWARD_YAW := 0.2
const SIDE_OFFSET := 0.38
## المرايا تميل قليلاً للأسفل لتُظهر الطريق أكثر من السماء.
const DOWNWARD_PITCH := 0.07
const ADJUST_LIMIT := 0.16

var car: PlayerCar
## عدد المرايا العاملة: 3 الكل، 1 الوسطى فقط، 0 بلا مرايا.
var active_count := 3
var enabled := true
## كل كم إطاراً تُرسم مرآة (من مستوى الرسوم): 1 مرآة في كل إطار، 3 مرآة كل ثلاثة إطارات.
var frame_interval := 1

var _viewports: Dictionary = {}
var _cameras: Dictionary = {}
var _adjust := {Mirror.LEFT: Vector2.ZERO, Mirror.CENTER: Vector2.ZERO, Mirror.RIGHT: Vector2.ZERO}
var _turn := 0
var _frame := 0


func setup(player_car: PlayerCar) -> void:
	car = player_car
	name = "MirrorSystem"
	for mirror: Mirror in [Mirror.LEFT, Mirror.CENTER, Mirror.RIGHT]:
		var viewport := SubViewport.new()
		viewport.size = SIZES[mirror]
		# المرآة صغيرة: نماذج السيارات فيها بأقل تفاصيلها.
		viewport.mesh_lod_threshold = 8.0
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		viewport.msaa_3d = Viewport.MSAA_DISABLED
		viewport.positional_shadow_atlas_size = 0
		viewport.gui_disable_input = true
		add_child(viewport)
		var camera := Camera3D.new()
		camera.fov = FOVS[mirror]
		camera.near = 0.3
		# ما بعد 110 متراً لا يُميَّز في مرآة صغيرة، وقطع الخريطة الأبعد لا تُرسم لها.
		camera.far = 110.0
		# الشمس بلا ظل: ظل في صورة 176 بكسل لا يُرى، وخريطته كانت تُرسم لكل مرآة من جديد (القرار 232).
		camera.cull_mask = Atmosphere.MIRROR_CAMERA_MASK
		viewport.add_child(camera)
		_viewports[mirror] = viewport
		_cameras[mirror] = camera


func texture(mirror: Mirror) -> ViewportTexture:
	return _viewports[mirror].get_texture()


func is_active(mirror: Mirror) -> bool:
	if not enabled or active_count <= 0:
		return false
	return active_count >= 3 or mirror == Mirror.CENTER


## يضبط اتجاه مرآة (بالسحب عليها في وضع الضبط).
func adjust(mirror: Mirror, relative: Vector2) -> void:
	var value: Vector2 = _adjust[mirror] + relative * 0.002
	_adjust[mirror] = value.clampf(-ADJUST_LIMIT, ADJUST_LIMIT)


func _process(_delta: float) -> void:
	if car == null:
		return
	var active: Array[Mirror] = []
	for mirror: Mirror in _viewports:
		if is_active(mirror):
			active.append(mirror)
	if active.is_empty():
		return
	_frame += 1
	if _frame < frame_interval:
		return
	_frame = 0
	_turn = (_turn + 1) % active.size()
	var mirror := active[_turn]
	_cameras[mirror].global_transform = car.global_transform * _mount(mirror)
	_viewports[mirror].render_target_update_mode = SubViewport.UPDATE_ONCE


## موضع كاميرا المرآة في إحداثيات السيارة. الكاميرا تنظر على -Z أي إلى الخلف.
func _mount(mirror: Mirror) -> Transform3D:
	var tweak: Vector2 = _adjust[mirror]
	var half_width := car.body_size.x * 0.5
	match mirror:
		Mirror.LEFT:
			return Transform3D(
				Basis(Vector3.UP, -OUTWARD_YAW - tweak.x) * Basis(Vector3.RIGHT, -DOWNWARD_PITCH - tweak.y),
				Vector3(half_width + SIDE_OFFSET, car.driver_eye.y - 0.12, car.driver_eye.z + 0.45))
		Mirror.RIGHT:
			return Transform3D(
				Basis(Vector3.UP, OUTWARD_YAW - tweak.x) * Basis(Vector3.RIGHT, -DOWNWARD_PITCH - tweak.y),
				Vector3(-half_width - SIDE_OFFSET, car.driver_eye.y - 0.12, car.driver_eye.z + 0.45))
	return Transform3D(
		Basis(Vector3.UP, -tweak.x) * Basis(Vector3.RIGHT, -DOWNWARD_PITCH - tweak.y),
		# المرآة الوسطى ترى من الزجاج الخلفي: الكاميرا عند مؤخرة السيارة حتى لا يحجبها جسمها.
		Vector3(0.0, car.driver_eye.y, -car.body_size.z * 0.5 + 0.1))
