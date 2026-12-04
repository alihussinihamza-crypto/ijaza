extends GutTest
## واجهة القيادة وجلسة الساحة: اللمس المتعدد، فحص ما قبل الانطلاق، الركن، الأقماع، والإعدادات.

const SESSION_SCENE := "res://scenes/world/driving_session.tscn"
const Step := PreDriveChecklist.Step

var _session: DrivingSession
var _saved: Dictionary = {}
var _saved_record_path := ""


func before_all() -> void:
	# الخروج من الساحة وإعادتها يحاسبان القيادة في سجل السائق: سجل اختبار، لا سجل اللاعب.
	_saved_record_path = DriverRecord.save_path
	DriverRecord.save_path = "user://test_hud_yard_record.json"
	for key: String in GameSettings.DEFAULTS:
		_saved[key] = GameSettings.value(key)
	# واجهة إطار الاختبارات نفسها تغطي جزءاً من الشاشة وتلتقط اللمس المحاكى، فتُخفى هنا.
	_set_gut_layer_visible(false)


func before_each() -> void:
	for key: String in GameSettings.DEFAULTS:
		SaveSystem.set_setting(key, GameSettings.DEFAULTS[key])
	Localization.apply_locale("ar", false)
	_session = load(SESSION_SCENE).instantiate()
	add_child_autofree(_session)
	await _frames(20)


func after_each() -> void:
	_release_all_touches()
	get_tree().paused = false


func after_all() -> void:
	if FileAccess.file_exists(DriverRecord.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DriverRecord.save_path))
	DriverRecord.save_path = _saved_record_path
	for key: String in _saved:
		SaveSystem.set_setting(key, _saved[key])
	_set_gut_layer_visible(true)


func _set_gut_layer_visible(shown: bool) -> void:
	var layer := get_tree().root.get_node_or_null("GutRunner/GutLayer") as CanvasLayer
	if layer != null:
		layer.visible = shown


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


var _touching: Dictionary = {}


func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = _to_window(at)
	event.pressed = pressed
	Input.parse_input_event(event)
	if pressed:
		_touching[index] = at
	else:
		_touching.erase(index)


func _drag(index: int, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = _to_window(to)
	event.relative = _to_window(to) - _to_window(_touching.get(index, to))
	Input.parse_input_event(event)
	_touching[index] = to


## نافذة الاختبار بلا شاشة صغيرة جداً، فتُحوَّل مواضع اللوحة إلى بكسلات النافذة كما يرسلها الهاتف.
func _to_window(canvas_position: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * canvas_position


func _release_all_touches() -> void:
	for index: int in _touching.keys():
		_touch(index, _touching[index], false)


func _center(control: Control) -> Vector2:
	return control.global_position + control.size * 0.5


func _hud() -> DrivingHud:
	return _session.hud


func test_three_fingers_work_at_once_on_wheel_pedal_and_signal() -> void:
	var hud := _hud()
	var wheel := hud._wheel
	var rim_top := wheel.global_position + Vector2(wheel.size.x * 0.5, 16)
	var rim_right := wheel.global_position + Vector2(wheel.size.x - 16, wheel.size.y * 0.5)
	_touch(0, rim_top, true)
	await _frames(2)
	_drag(0, rim_right)
	await _frames(2)
	assert_lt(wheel.steer, -0.3, "dragging clockwise steers right")

	_touch(1, hud._gas.global_position + Vector2(hud._gas.size.x * 0.5, 10), true)
	await _frames(30)
	assert_gt(_session.car.input.throttle, 0.8, "second finger presses the gas fully")
	assert_lt(_session.car.input.steer, -0.3, "the wheel is still held by the first finger")

	_touch(2, _center(hud._signal_left), true)
	await _frames(2)
	assert_eq(_session.car.controls.indicator, CarControls.Indicator.LEFT, "third finger works the indicator")
	_touch(2, _center(hud._signal_left), false)

	_touch(1, Vector2.ZERO, false)
	_touch(0, rim_right, false)
	await _frames(60)
	assert_almost_eq(_session.car.input.throttle, 0.0, 0.01, "the pedal springs back")
	assert_almost_eq(wheel.steer, 0.0, 0.05, "the wheel returns to centre")


func test_pedal_pressure_follows_finger_height() -> void:
	assert_eq(PedalControl.press_for(0.0, 200.0), 1.0, "top of the pedal is full pressure")
	assert_almost_eq(PedalControl.press_for(100.0, 200.0), 0.5, 0.001)
	assert_eq(PedalControl.press_for(195.0, 200.0), PedalControl.MIN_PRESS, "the bottom is a light press, never zero")
	var brake := _hud()._brake
	_touch(0, brake.global_position + Vector2(brake.size.x * 0.5, brake.size.y * 0.5), true)
	await _frames(30)
	assert_almost_eq(brake.value, 0.5, 0.05)
	assert_almost_eq(_session.car.input.brake, PedalControl.response(0.5, brake.curve), 0.05,
		"the brake response curve gives finer control in the light half")


func test_a_touch_is_not_counted_twice_through_the_emulated_mouse() -> void:
	var button := HudButton.new("HUD_ENGINE")
	add_child_autofree(button)
	watch_signals(button)
	var emulated := InputEventMouseButton.new()
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	emulated.button_index = MOUSE_BUTTON_LEFT
	emulated.pressed = true
	button._gui_input(emulated)
	assert_signal_emit_count(button, "pressed", 0, "the emulated click is ignored")
	var real := InputEventMouseButton.new()
	real.button_index = MOUSE_BUTTON_LEFT
	real.pressed = true
	button._gui_input(real)
	assert_signal_emit_count(button, "pressed", 1, "a real mouse click works on a computer")


func test_horn_sounds_while_the_wheel_hub_is_held() -> void:
	var wheel := _hud()._wheel
	_touch(0, _center(wheel), true)
	await _frames(15)
	assert_true(_session.car.controls.horn)
	assert_almost_eq(wheel.steer, 0.0, 0.001, "pressing the hub does not steer")
	_touch(0, _center(wheel), false)
	await _frames(2)
	assert_false(_session.car.controls.horn)


func test_a_quick_tap_on_the_hub_gives_a_short_beep() -> void:
	var wheel := _hud()._wheel
	_touch(0, _center(wheel), true)
	await _frames(2)
	_touch(0, _center(wheel), false)
	await _frames(2)
	assert_true(_session.car.controls.horn, "beeps on the tap")
	await _frames(30)
	assert_false(_session.car.controls.horn, "and stops by itself")


## في تسجيل صاحب المشروع كان الإصبع يبدأ من وسط المقود ثم يسحب: يجب أن يوجّه لا أن يزمّر.
func test_grabbing_the_hub_and_dragging_steers_instead_of_honking() -> void:
	var wheel := _hud()._wheel
	var hub := _center(wheel)
	_touch(0, hub + Vector2(0, -20), true)
	await _frames(2)
	for step in range(1, 9):
		_drag(0, hub + Vector2(step * 12.0, -20))
		await _frames(1)
	assert_lt(wheel.steer, -0.2, "dragging to the right from the hub steers right")
	assert_false(_session.car.controls.horn, "no horn while steering")
	_touch(0, Vector2.ZERO, false)


func test_a_stuck_car_gets_a_recovery_button_that_puts_it_back() -> void:
	var car := _session.car
	var hud := _hud()
	_session.toggle_engine()
	car.controls.handbrake = false
	hud._on_gear(Drivetrain.Selector.DRIVE)
	# تسير أولاً ليُسجَّل موضع آمن.
	car.linear_velocity = car.global_basis.z * 6.0
	await _frames(90)
	assert_false(_session.stuck)
	assert_false(hud._recover.visible)
	var safe_z := car.global_position.z
	# ثم يعترضها حاجز والسائق يضغط الوقود دون أن تتحرك.
	car.place_at(Transform3D(car.global_basis, car.global_position))
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 3, 1)
	shape.shape = box
	wall.add_child(shape)
	add_child_autofree(wall)
	wall.global_transform = car.global_transform * Transform3D(Basis(), Vector3(0, 1.5, car.body_size.z * 0.5 + 0.6))
	_touch(1, hud._gas.global_position + Vector2(hud._gas.size.x * 0.5, 10), true)
	await _frames(int(DrivingSession.STUCK_AFTER_S * 60) + 60)
	assert_true(_session.stuck, "pressing the gas without moving means stuck")
	assert_true(hud._recover.visible)
	_touch(1, Vector2.ZERO, false)
	var stuck_z := car.global_position.z
	_touch(0, _center(hud._recover), true)
	await _frames(3)
	_touch(0, Vector2.ZERO, false)
	await _frames(30)
	assert_false(_session.stuck)
	assert_false(hud._recover.visible)
	assert_true(car.is_upright(), "back on its wheels")
	assert_gt(absf(car.global_position.z - stuck_z), 1.0, "moved away from where it was stuck")
	assert_almost_eq(car.global_position.z, safe_z, 12.0, "near where it was last driving safely")
	assert_true(car.drivetrain.engine_running, "the engine and the lesson carry on")


func test_steering_buttons_mode_replaces_the_wheel() -> void:
	GameSettings.set_value("controls/steering_mode", "buttons")
	await _frames(2)
	var hud := _hud()
	assert_false(hud._wheel.visible)
	assert_true(hud._steer_left.visible)
	_touch(0, _center(hud._steer_left), true)
	await _frames(40)
	assert_gt(_session.car.input.steer, 0.8, "holding the left button steers left")
	_touch(0, _center(hud._steer_left), false)
	await _frames(40)
	assert_almost_eq(_session.car.input.steer, 0.0, 0.05)


func test_left_handed_layout_swaps_sides_but_not_pedal_order() -> void:
	var hud := _hud()
	assert_lt(hud._wheel.position.x, hud._brake.position.x, "default: wheel on the left")
	assert_lt(hud._brake.position.x, hud._gas.position.x, "brake is left of the gas")
	GameSettings.set_value("controls/left_handed", true)
	await _frames(2)
	assert_gt(hud._wheel.position.x, hud._gas.position.x, "left-handed: wheel on the right")
	assert_lt(hud._brake.position.x, hud._gas.position.x, "pedal order never flips")
	assert_lt(hud._signal_left.position.x, hud._signal_right.position.x, "left indicator stays on the left")


func test_layout_does_not_flip_with_language() -> void:
	var hud := _hud()
	var wheel_x := hud._wheel.position.x
	var gas_x := hud._gas.position.x
	var tile: HudButton = hud._dashboard._tiles["engine"]
	var tile_x := tile.global_position.x
	Localization.apply_locale("en", false)
	await _frames(2)
	assert_eq(hud._wheel.position.x, wheel_x)
	assert_eq(hud._gas.position.x, gas_x)
	assert_eq(tile.global_position.x, tile_x)
	assert_gt(tile_x, hud._dashboard.global_position.x, "dashboard lights sit inside the dashboard")


func test_full_pre_drive_check_in_order_is_reported_perfect() -> void:
	var car := _session.car
	var hud := _hud()
	watch_signals(_session)
	hud._toggle_adjust()
	hud._toggle_adjust()
	car.controls.toggle(&"seatbelt")
	_session.toggle_engine()
	assert_true(car.drivetrain.engine_running, "starts in P")
	await _frames(int(DashboardLogic.BULB_CHECK_S * 60) + 10)
	car.controls.toggle_indicator(CarControls.Indicator.LEFT)
	await _frames(2)
	_touch(0, _center(hud._mirror_views[MirrorSystem.Mirror.LEFT]), true)
	await _frames(2)
	_touch(0, Vector2.ZERO, false)
	car.controls.toggle(&"handbrake")
	hud._on_gear(Drivetrain.Selector.DRIVE)
	await _frames(240)
	assert_true(_session.checklist.is_finished, "the car has moved off")
	assert_true(_session.checklist.result.perfect)
	assert_signal_emitted_with_parameters(_session, "toast", [tr("TOAST_CHECK_PERFECT")])


func test_moving_off_without_the_belt_is_reported() -> void:
	var car := _session.car
	_session.toggle_engine()
	car.controls.toggle(&"handbrake")
	_hud()._on_gear(Drivetrain.Selector.DRIVE)
	await _frames(240)
	var result := _session.checklist.result
	assert_false(result.perfect)
	assert_has(result.missed, Step.SEATBELT)
	assert_has(result.missed, Step.SIGNAL)
	assert_true(DashboardLogic.compute(car.dashboard_state())["seatbelt"], "belt warning is lit")


func test_selecting_drive_while_reversing_is_refused_with_a_hint() -> void:
	var car := _session.car
	watch_signals(_hud())
	_session.toggle_engine()
	car.controls.handbrake = false
	_hud()._on_gear(Drivetrain.Selector.REVERSE)
	car.linear_velocity = -car.global_basis.z * 4.0
	await _frames(3)
	_hud()._on_gear(Drivetrain.Selector.PARK)
	assert_eq(car.drivetrain.selector, Drivetrain.Selector.REVERSE, "P is refused while moving")
	assert_true(_hud()._toast_panel.visible)
	assert_eq(_hud()._toast_label.text, tr("HINT_STOP_BEFORE_PARK"))


func test_parking_inside_a_bay_is_recognised() -> void:
	var car := _session.car
	for bay: Dictionary in _session.yard.bays():
		car.reset_to(TrainingYard.pose_at(bay.center, bay.heading_deg, 0.05))
		await _frames(60)
		assert_eq(_session.parked_bay, bay.id, "%s is recognised with the handbrake on" % bay.id)
	car.reset_to(_session.yard.spawn_pose)
	await _frames(30)
	assert_eq(_session.parked_bay, "", "the lane is not a parking bay")


func test_hitting_a_cone_knocks_it_over_and_is_counted() -> void:
	var car := _session.car
	var corridor: Array = []
	for group: Dictionary in _session.yard.layout.cone_groups:
		if group.id == "corridor":
			corridor = group.positions
	var cone: Array = corridor[0]
	car.reset_to(TrainingYard.pose_at([cone[0], cone[1] - 6.0], 0.0, 0.05))
	car.controls.handbrake = false
	car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	await _frames(20)
	car.linear_velocity = car.global_basis.z * 8.0
	await _frames(90)
	assert_gt(_session.yard.cones.knocked_count(), 0)
	_session.restart()
	await _frames(5)
	assert_eq(_session.yard.cones.knocked_count(), 0, "restart stands the cones back up")
	assert_false(_session.checklist.is_finished)


func test_camera_modes_cycle_and_top_view_switches_mirrors_off() -> void:
	var rig := _session.rig
	var seen: Array = []
	for i in CameraRig.Mode.size():
		seen.append(rig.mode)
		if rig.mode == CameraRig.Mode.TOP:
			assert_false(_session.mirrors.enabled, "no mirrors from above")
			assert_false(_hud()._mirror_views[MirrorSystem.Mirror.CENTER].visible)
		else:
			assert_true(_session.mirrors.enabled)
		rig.cycle_mode()
		await _frames(2)
	assert_eq(seen.size(), CameraRig.Mode.size())
	assert_eq(rig.mode, seen[0], "cycles back to the first view")


func test_mirror_setting_limits_how_many_mirrors_render() -> void:
	var mirrors := _session.mirrors
	assert_true(mirrors.is_active(MirrorSystem.Mirror.LEFT))
	GameSettings.set_value("graphics/mirrors", 1)
	assert_false(mirrors.is_active(MirrorSystem.Mirror.LEFT))
	assert_true(mirrors.is_active(MirrorSystem.Mirror.CENTER))
	GameSettings.set_value("graphics/mirrors", 0)
	assert_false(mirrors.is_active(MirrorSystem.Mirror.CENTER))


func test_wet_surface_setting_reaches_the_car() -> void:
	var dry := _session.car.surface_friction
	GameSettings.set_value("game/surface", "wet_asphalt")
	assert_lt(_session.car.surface_friction, dry)
	assert_eq(_session.car.surface_friction, ContentDB.get_doc("physics").surfaces.wet_asphalt.friction)


func test_pause_freezes_the_car_and_resume_releases_it() -> void:
	var hud := _hud()
	hud._open_pause()
	assert_true(get_tree().paused)
	assert_true(hud._pause_menu.visible)
	hud._close_pause()
	assert_false(get_tree().paused)


func test_warning_light_card_shows_meaning_and_action() -> void:
	var hud := _hud()
	hud._open_card("oil")
	var record := ContentDB.find_record("dashboard_lights", "oil")
	assert_true(hud._card.visible)
	assert_true(get_tree().paused, "the game waits while the card is read")
	assert_eq(hud._card_labels["meaning"].text, record.meaning.ar)
	assert_eq(hud._card_labels["action"].text, record.action.ar)
	hud._close_card()
	assert_false(get_tree().paused)


func test_manual_car_shows_a_clutch_and_numbered_gears() -> void:
	# السيارة اليدوية تُشترى من الكراج أولاً (في سجل اختبار، لا سجل اللاعب).
	var record_path := DriverRecord.save_path
	DriverRecord.save_path = "user://test_hud_record.json"
	var economy := Economy.open()
	assert_true(economy.buy("sedan_manual"))
	economy.save()
	SaveSystem.set_setting("game/vehicle", "sedan_manual")
	var manual: DrivingSession = load(SESSION_SCENE).instantiate()
	add_child_autofree(manual)
	await _frames(10)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DriverRecord.save_path))
	DriverRecord.save_path = record_path
	assert_true(manual.hud._clutch.visible)
	assert_true(manual.hud._gear_buttons.has("5"))
	assert_false(manual.hud._gear_buttons.has("P"))
	assert_lt(manual.hud._clutch.position.x, manual.hud._brake.position.x, "clutch is left of the brake")


func test_every_driving_control_is_on_screen_and_none_overlap() -> void:
	var hud := _hud()
	var screen := Rect2(Vector2.ZERO, hud._root.get_viewport_rect().size)
	var controls: Array[Control] = [hud._wheel, hud._gas, hud._brake, hud._handbrake, hud._dashboard, hud._signal_left,
		hud._signal_right, hud._hazards, hud._pause_button, hud._camera_button, hud._engine, hud._belt, hud._switches_toggle, hud._gear_row]
	for control in controls:
		var rect := Rect2(control.global_position, control.size)
		assert_true(screen.encloses(rect), "%s fits the screen" % control.name)
	for i in controls.size():
		for j in range(i + 1, controls.size()):
			var a := Rect2(controls[i].global_position, controls[i].size)
			var b := Rect2(controls[j].global_position, controls[j].size)
			assert_false(a.intersects(b), "%s and %s do not overlap" % [controls[i].get_class(), controls[j].get_class()])


func test_the_camera_button_names_the_current_view() -> void:
	var hud := _hud()
	_session.rig.set_mode(CameraRig.Mode.COCKPIT)
	assert_eq(hud._camera_button.caption, tr("CAMERA_VIEW_COCKPIT"))
	assert_true(_session.mirrors.enabled, "mirrors stay on from the driver seat")


func test_rule_thresholds_read_the_finger_not_the_curved_pedal() -> void:
	# القرار 381: «ضغط الوقود ليتحرك» و«يفرمل بقوة» يُقاسان بموضع الإصبع. نصف دواسة الوقود يطلب ثلثها بعد المنحنى.
	var gas := _hud()._gas
	_touch(0, gas.global_position + Vector2(gas.size.x * 0.5, gas.size.y * 0.5), true)
	await _frames(30)
	var input := _session.car.input
	assert_almost_eq(input.throttle, PedalControl.response(gas.value, gas.curve), 0.01, "the car gets the curved pedal")
	assert_almost_eq(input.gas_pressed(), gas.value, 0.01, "the rules see where the finger is")
	assert_gt(input.gas_pressed(), LawSession.HOLD_RELEASE_THROTTLE, "half the pedal is a deliberate press")
	assert_gt(input.gas_pressed(), DrivingSession.STUCK_THROTTLE)
	assert_lt(input.throttle, LawSession.HOLD_RELEASE_THROTTLE, "measured after the curve it was not (the bug)")
	_touch(0, gas.global_position + Vector2(gas.size.x * 0.5, gas.size.y * 0.5), false)
	await _frames(30)
	# ما كتبه غير الواجهة (السائق الآلي، الاختبارات) يُقرأ كما هو.
	input.throttle = 0.6
	assert_eq(input.gas_pressed(), 0.6)


func test_tapping_the_camera_button_does_not_reapply_every_setting() -> void:
	# المنظور يُحفظ في camera/view: كان كل نقر يعيد تطبيق النافذة والجو والقبضة وتخطيط الواجهة كله.
	var car := _session.car
	car.set_surface_friction(0.123)
	_session.rig.set_mode(CameraRig.Mode.FAR)
	_session.rig.set_mode(CameraRig.Mode.CHASE)
	assert_eq(str(GameSettings.value(CameraRig.SETTING)), "chase", "the view is still remembered")
	assert_eq(car.surface_friction, 0.123, "the session did not re-apply its settings for a camera tap")
	assert_eq(_hud()._camera_button.caption, tr("CAMERA_VIEW_CHASE"), "the caption still follows the view")
	_session.apply_settings()
