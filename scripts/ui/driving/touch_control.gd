class_name TouchControl
extends Control
## أساس كل أدوات القيادة على الشاشة.
## أزرار Godot العادية تستجيب لإصبع واحد فقط (عبر فأرة محاكاة)، والسائق يحتاج إصبعاً على المقود
## وآخر على الدواسة وثالثاً على الإشارة. لذلك تتابع كل أداة هنا إصبعها الخاص برقمه.

const NO_POINTER := -100
const MOUSE_POINTER := -2

var _pointer := NO_POINTER


func _init() -> void:
	# عنصر خارج الشجرة يأخذ اتجاه اللغة (يمين-يسار بالعربية) فتنعكس مواضع أبنائه.
	# أدوات القيادة ثابتة الاتجاه دائماً.
	layout_direction = Control.LAYOUT_DIRECTION_LTR


func is_held() -> bool:
	return _pointer != NO_POINTER


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _pointer == NO_POINTER:
				_pointer = touch.index
				_pointer_down(touch.position)
			accept_event()
		elif touch.index == _pointer:
			_release()
			accept_event()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _pointer:
			_pointer_move(drag.position, drag.relative)
			accept_event()
	elif event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		# اللمس يولّد أيضاً نقرة فأرة محاكاة: نتجاهلها حتى لا يُحتسب الحدث مرتين.
		if click.device == InputEvent.DEVICE_ID_EMULATION or click.button_index != MOUSE_BUTTON_LEFT:
			return
		if click.pressed and _pointer == NO_POINTER:
			_pointer = MOUSE_POINTER
			_pointer_down(click.position)
		elif not click.pressed and _pointer == MOUSE_POINTER:
			_release()
		accept_event()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if motion.device != InputEvent.DEVICE_ID_EMULATION and _pointer == MOUSE_POINTER:
			_pointer_move(motion.position, motion.relative)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_held() and not is_visible_in_tree():
		_release()


func _release() -> void:
	_pointer = NO_POINTER
	_pointer_up()


func _pointer_down(_position: Vector2) -> void:
	pass


func _pointer_move(_position: Vector2, _relative: Vector2) -> void:
	pass


func _pointer_up() -> void:
	pass
