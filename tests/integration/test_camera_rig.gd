extends GutTest
## كاميرات القيادة (القرار 370) وعون المقود (القرار 372): الدوران بين المناظير، حفظ المختار،
## الذراع التي تقصر أمام الجدار، المقصورة في منظور المقعد، وحد القبضة في المقود.

var _saved: Variant
var _root: Node3D


func before_each() -> void:
	_saved = GameSettings.value(CameraRig.SETTING)
	SaveSystem.set_setting(CameraRig.SETTING, "chase")
	_root = Node3D.new()
	add_child_autofree(_root)
	_add_box(Vector3(0, -0.5, 0), Vector3(200, 1, 200))


func after_each() -> void:
	SaveSystem.set_setting(CameraRig.SETTING, _saved)


func _add_box(center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = center
	_root.add_child(body)
	return body


func _car() -> PlayerCar:
	var car := PlayerCar.create(ContentDB.find_record("vehicles", GameSettings.vehicle_id()))
	_root.add_child(car)
	car.place_at(Transform3D(Basis(), Vector3(0, 0.05, 0)))
	return car


func _rig(car: PlayerCar) -> CameraRig:
	var rig := CameraRig.new()
	_root.add_child(rig)
	rig.setup(car)
	return rig


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func test_the_camera_button_cycles_every_view_and_comes_back() -> void:
	var rig := _rig(_car())
	assert_eq(rig.mode, CameraRig.Mode.CHASE)
	var seen := {}
	for i in CameraRig.Mode.size():
		seen[rig.mode] = true
		rig.cycle_mode()
	assert_eq(seen.size(), 5, "close chase, far chase, bonnet, driver seat, top")
	assert_eq(rig.mode, CameraRig.Mode.CHASE)


func test_the_chosen_view_is_remembered_for_the_next_drive() -> void:
	var rig := _rig(_car())
	rig.set_mode(CameraRig.Mode.COCKPIT)
	assert_eq(str(GameSettings.value(CameraRig.SETTING)), "cockpit")
	var next := _rig(_car())
	assert_eq(next.mode, CameraRig.Mode.COCKPIT, "a new drive starts in the saved view")


func test_top_view_and_the_seat_adjustment_are_not_remembered() -> void:
	var rig := _rig(_car())
	rig.set_mode(CameraRig.Mode.FAR)
	rig.set_mode(CameraRig.Mode.TOP)
	assert_eq(str(GameSettings.value(CameraRig.SETTING)), "far", "top-down is a parking aid, not a driving view")
	rig.set_mode(CameraRig.Mode.COCKPIT, false)
	assert_eq(str(GameSettings.value(CameraRig.SETTING)), "far", "the seat panel switches the view only for a moment")
	SaveSystem.set_setting(CameraRig.SETTING, "top")
	assert_eq(CameraRig.saved_mode(), CameraRig.Mode.CHASE)
	SaveSystem.set_setting(CameraRig.SETTING, "nonsense")
	assert_eq(CameraRig.saved_mode(), CameraRig.Mode.CHASE)


func test_the_chase_camera_never_goes_through_a_wall_behind_the_car() -> void:
	var car := _car()
	var rig := _rig(car)
	await _frames(20)
	var free_z := rig.camera.global_position.z
	assert_lt(free_z, -4.5, "with nothing behind, the camera sits well behind the car")
	# جدار على 3 أمتار خلف السيارة.
	_add_box(Vector3(0, 2, -3.0), Vector3(12, 4, 0.4))
	await _frames(10)
	assert_gt(rig.camera.global_position.z, -2.8 + 0.1, "the boom shortens to stay in front of the wall")
	assert_lt(rig.boom_length, 4.0)


func test_traffic_and_cones_do_not_shorten_the_boom() -> void:
	var car := _car()
	var rig := _rig(car)
	# سيارة مرور واقفة خلفنا عند الإشارة: AnimatableBody3D كما يبنيها TrafficView (صنف فرعي من StaticBody3D).
	var queued := AnimatableBody3D.new()
	queued.add_to_group("traffic")
	queued.add_to_group(CameraRig.VEHICLE_GROUP)
	queued.add_child(_box_shape(Vector3(1.8, 1.5, 4.4)))
	queued.position = Vector3(0, 0.75, -5.4)
	_root.add_child(queued)
	await _frames(10)
	assert_lt(rig.camera.global_position.z, -4.5, "a car queued 3 m behind at a red light does not pull the camera into ours")
	assert_false(CameraRig.is_world_geometry(queued))
	_root.remove_child(queued)
	queued.free()
	# دورية واقفة خلفنا (جسم ثابت مثل PatrolView) ومخروط.
	var patrol := StaticBody3D.new()
	patrol.add_to_group(CameraRig.VEHICLE_GROUP)
	patrol.add_child(_box_shape(Vector3(1.9, 1.6, 4.6)))
	patrol.position = Vector3(0, 0.8, -5.5)
	_root.add_child(patrol)
	var cone := RigidBody3D.new()
	cone.add_to_group("cone")
	cone.freeze = true
	cone.add_child(_box_shape(Vector3(0.4, 0.7, 0.4)))
	cone.position = Vector3(0, 0.35, -3.0)
	_root.add_child(cone)
	await _frames(10)
	assert_lt(rig.camera.global_position.z, -4.5, "a patrol stopped behind us during a stop is not a wall")
	assert_false(CameraRig.is_world_geometry(patrol))
	assert_true(CameraRig.is_world_geometry(_add_box(Vector3(0, 2, 40), Vector3(1, 1, 1))))


func _box_shape(size: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	return shape


func test_driver_seat_view_shows_the_cabin_and_others_hide_it() -> void:
	var car := _car()
	var rig := _rig(car)
	var interior := car.get_node("Interior") as Node3D
	assert_false(interior.visible)
	rig.set_mode(CameraRig.Mode.COCKPIT)
	assert_true(interior.visible)
	assert_not_null(interior.find_child("SteeringWheel", true, false))
	rig.set_mode(CameraRig.Mode.HOOD)
	assert_false(interior.visible)


func test_the_view_widens_and_pulls_back_with_speed() -> void:
	assert_eq(CameraRig.zoom_for(0.0), 0.0)
	assert_eq(CameraRig.zoom_for(500.0), 1.0)
	assert_lt(CameraRig.zoom_for(30.0), CameraRig.zoom_for(60.0))
	assert_almost_eq(CameraRig.smoothing(5.0, 0.0), 0.0, 0.0001)
	# التنعيم لا يتأثر بطول الإطار: إطاران بنصف المدة يساويان إطاراً واحداً.
	var half := CameraRig.smoothing(5.0, 0.008)
	assert_almost_eq(1.0 - (1.0 - half) * (1.0 - half), CameraRig.smoothing(5.0, 0.016), 0.0001)


func test_steering_assist_keeps_the_wheels_within_grip_at_speed() -> void:
	var car := _car()
	var limit := car.max_steer
	assert_eq(car.assisted_steering_target(1.0, 1.0, limit), limit, "parking speed: full lock")
	var fast := car.assisted_steering_target(1.0, 25.0, limit)
	assert_lt(fast, limit * 0.3, "at 90 km/h a full swipe cannot ask more than the tyres hold")
	var lateral := 25.0 * 25.0 * tan(fast) / car.wheelbase
	assert_lt(lateral, car.surface_friction * 9.81 * 1.1)
	assert_eq(car.assisted_steering_target(-1.0, 25.0, limit), -fast)


func test_steering_assist_returns_to_centre_faster_than_it_turns_in() -> void:
	var car := _car()
	car.steering = 0.3
	var turning_in := car.assisted_steer_rate(1.0, 0.0)
	var letting_go := car.assisted_steer_rate(0.0, 0.0)
	assert_gt(letting_go, turning_in)
	assert_gt(car.assisted_steer_rate(1.0, 0.0), car.assisted_steer_rate(1.0, 1.0), "slower at speed")
