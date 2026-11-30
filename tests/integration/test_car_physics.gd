extends GutTest
## اختبارات فيزياء السيارة على عالم حقيقي: مسافات التوقف، الدوران، المنحدر، الزحف، والاصطدام.
## تُشغَّل مع --fixed-fps 60 حتى تتقدم المحاكاة أسرع من الزمن الحقيقي وبخطوة ثابتة.

const SETTLE_FRAMES := 45
const KMH := 1.0 / 3.6

var _physics: Dictionary
var _car: PlayerCar


func before_all() -> void:
	_physics = ContentDB.get_doc("physics")


func before_each() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3000, 1, 3000)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	add_child_autofree(ground)


func _spawn(vehicle_id: String, pose: Transform3D = Transform3D(Basis(), Vector3(0, 0.05, 0))) -> PlayerCar:
	# سيارة سابقة في الاختبار نفسه تُزال، حتى لا تصطدم بها السيارة الجديدة.
	if is_instance_valid(_car):
		_car.free()
	_car = PlayerCar.create(ContentDB.find_record("vehicles", vehicle_id))
	add_child_autofree(_car)
	_car.global_transform = pose
	_car.controls.handbrake = false
	return _car


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _set_friction(car: PlayerCar, surface: String) -> void:
	car.set_surface_friction(_physics.surfaces[surface].friction)


## يسرّع السيارة فوراً إلى السرعة المطلوبة، يضغط الفرامل للآخر، ويعيد مسافة التوقف بالمتر.
func _stopping_distance(vehicle_id: String, surface: String, kmh: float) -> float:
	var car := _spawn(vehicle_id)
	_set_friction(car, surface)
	car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	await _frames(SETTLE_FRAMES)
	car.linear_velocity = car.global_basis.z * kmh * KMH
	await _frames(2)
	var start := car.global_position
	car.input.brake = 1.0
	var guard := 0
	while car.linear_velocity.length() > 0.15 and guard < 3000:
		await get_tree().physics_frame
		guard += 1
	return car.global_position.distance_to(start)


func _expected_distance(surface: String, kmh: float) -> float:
	var speed := kmh * KMH
	return speed * speed / (2.0 * _physics.surfaces[surface].friction * _physics.gravity)


func _assert_stop(vehicle_id: String, surface: String, kmh: float) -> void:
	var measured: float = await _stopping_distance(vehicle_id, surface, kmh)
	var expected := _expected_distance(surface, kmh)
	var tolerance: float = _physics.stopping_distance_test.tolerance
	gut.p("%s %s %d km/h: measured %.1f m, expected %.1f m" % [vehicle_id, surface, kmh, measured, expected])
	assert_almost_eq(measured, expected, expected * tolerance,
		"%s on %s from %d km/h" % [vehicle_id, surface, kmh])


func test_stopping_distance_dry_40() -> void:
	await _assert_stop("hatchback_auto", "dry_asphalt", 40)


func test_stopping_distance_dry_60() -> void:
	await _assert_stop("hatchback_auto", "dry_asphalt", 60)


func test_stopping_distance_dry_100() -> void:
	await _assert_stop("hatchback_auto", "dry_asphalt", 100)


func test_stopping_distance_wet_40() -> void:
	await _assert_stop("hatchback_auto", "wet_asphalt", 40)


func test_stopping_distance_wet_60() -> void:
	await _assert_stop("hatchback_auto", "wet_asphalt", 60)


func test_stopping_distance_wet_100() -> void:
	await _assert_stop("hatchback_auto", "wet_asphalt", 100)


func test_stopping_distance_is_the_same_for_every_car() -> void:
	for vehicle_id in ["sedan_manual", "pickup_auto", "suv_4x4"]:
		await _assert_stop(vehicle_id, "dry_asphalt", 60)


func test_wet_road_takes_clearly_longer_than_dry() -> void:
	var dry: float = await _stopping_distance("hatchback_auto", "dry_asphalt", 60)
	var wet: float = await _stopping_distance("hatchback_auto", "wet_asphalt", 60)
	assert_gt(wet, dry * 1.5)


func test_half_brake_pedal_stops_later_than_full() -> void:
	var car := _spawn("hatchback_auto")
	car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	await _frames(SETTLE_FRAMES)
	car.linear_velocity = car.global_basis.z * 60.0 * KMH
	var start := car.global_position
	car.input.brake = 0.3
	var guard := 0
	while car.linear_velocity.length() > 0.15 and guard < 3000:
		await get_tree().physics_frame
		guard += 1
	assert_gt(car.global_position.distance_to(start), _expected_distance("dry_asphalt", 60) * 1.3)


func test_car_settles_level_at_its_design_height() -> void:
	var car := _spawn("hatchback_auto")
	await _frames(90)
	assert_almost_eq(car.global_position.y, 0.0, 0.06, "body origin sits at ground level")
	assert_gt(car.global_basis.y.dot(Vector3.UP), 0.999, "sits level")
	assert_lt(car.linear_velocity.length(), 0.05, "at rest")


func test_automatic_creeps_then_brake_holds_it() -> void:
	var car := _spawn("hatchback_auto")
	await _frames(SETTLE_FRAMES)
	car.drivetrain.start_engine()
	car.drivetrain.request_selector(Drivetrain.Selector.DRIVE, 0.0)
	await _frames(360)
	assert_between(car.speed_kmh(), 3.0, 9.0, "creeps at walking pace")
	assert_gt(car.forward_speed, 0.0, "creeps forward along +Z")
	car.input.brake = 0.5
	await _frames(120)
	assert_lt(car.speed_kmh(), 0.3, "the brake holds the car against creep")


func test_reverse_moves_backward() -> void:
	var car := _spawn("hatchback_auto")
	await _frames(SETTLE_FRAMES)
	car.drivetrain.start_engine()
	car.drivetrain.request_selector(Drivetrain.Selector.REVERSE, 0.0)
	car.input.throttle = 0.4
	await _frames(180)
	assert_lt(car.forward_speed, -1.0)
	assert_lt(car.global_position.z, -1.0)


func test_zero_to_hundred_is_plausible_for_a_small_car() -> void:
	var car := _spawn("hatchback_auto")
	await _frames(SETTLE_FRAMES)
	car.drivetrain.start_engine()
	car.drivetrain.request_selector(Drivetrain.Selector.DRIVE, 0.0)
	car.input.throttle = 1.0
	var frames := 0
	while car.speed_kmh() < 100.0 and frames < 60 * 40:
		await get_tree().physics_frame
		frames += 1
	var seconds := frames / 60.0
	gut.p("0-100 km/h in %.1f s" % seconds)
	assert_between(seconds, 9.0, 20.0)


func test_positive_steer_turns_left_with_a_realistic_turning_radius() -> void:
	var car := _spawn("hatchback_auto")
	await _frames(SETTLE_FRAMES)
	car.drivetrain.start_engine()
	car.drivetrain.request_selector(Drivetrain.Selector.DRIVE, 0.0)
	car.input.steer = 1.0
	await _frames(240)
	assert_gt(car.global_position.x, 0.5, "+X is the driver's left")
	# نصف القطر من ثلاث نقاط على المسار.
	var points: Array[Vector3] = []
	for i in 3:
		points.append(car.global_position)
		await _frames(60)
	var radius := _circle_radius(points[0], points[1], points[2])
	var expected := car.wheelbase / sin(car.max_steer)
	gut.p("turning radius %.2f m (geometry gives %.2f m)" % [radius, expected])
	assert_almost_eq(radius, expected, expected * 0.2)


func _circle_radius(a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var bc := Vector2(c.x - b.x, c.z - b.z)
	var ca := Vector2(a.x - c.x, a.z - c.z)
	var area := absf(ab.cross(bc)) * 0.5
	return ab.length() * bc.length() * ca.length() / (4.0 * area) if area > 0.0001 else INF


func test_stays_upright_under_full_steering_at_speed() -> void:
	var car := _spawn("hatchback_auto")
	car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	await _frames(SETTLE_FRAMES)
	car.linear_velocity = car.global_basis.z * 70.0 * KMH
	car.input.steer = 1.0
	await _frames(180)
	assert_gt(car.global_basis.y.dot(Vector3.UP), 0.85, "does not roll over")


func _ramp(degrees: float) -> Transform3D:
	var ramp := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 1, 60)
	shape.shape = box
	ramp.add_child(shape)
	add_child_autofree(ramp)
	# الصعود في اتجاه +Z.
	var basis := Basis(Vector3.RIGHT, -deg_to_rad(degrees))
	ramp.global_transform = Transform3D(basis, Vector3(200, 5, 0))
	var surface := ramp.global_transform * Vector3(0, 0.5, 0)
	return Transform3D(basis, surface + basis.y * 0.05)


func test_handbrake_holds_on_a_hill_and_releasing_it_rolls_back() -> void:
	var car := _spawn("hatchback_auto", _ramp(8.0))
	car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	car.controls.handbrake = true
	await _frames(90)
	var held_at := car.global_position
	await _frames(180)
	assert_lt(car.global_position.distance_to(held_at), 0.05, "handbrake holds on 8 degrees")
	car.controls.handbrake = false
	await _frames(180)
	assert_gt(car.global_position.distance_to(held_at), 1.0, "rolls without it")
	assert_lt(car.forward_speed, 0.0, "rolls backward down the slope")


## في تسجيل صاحب المشروع علقت السيارة على حافة منحدر الساحة. الصعود من طرفه يجب أن يمرّ بلا اصطدام.
func test_car_drives_over_the_yard_ramp_without_a_crash() -> void:
	var yard := TrainingYard.new()
	add_child_autofree(yard)
	yard.setup(ContentDB.get_doc("training_yard"))
	var ramp: Dictionary = yard.layout.ramps[0]
	var start := TrainingYard.pose_at(ramp.start, ramp.heading_deg, 0.05)
	var car := _spawn("hatchback_auto", start * Transform3D(Basis(), Vector3(0, 0, -8.0)))
	watch_signals(car)
	await _frames(SETTLE_FRAMES)
	car.drivetrain.start_engine()
	car.drivetrain.request_selector(Drivetrain.Selector.DRIVE, 0.0)
	car.input.throttle = 0.45
	var highest := 0.0
	var total: float = ramp.length * 2.0 + ramp.top_length
	var guard := 0
	while (start.affine_inverse() * car.global_position).z < total + 4.0 and guard < 60 * 40:
		await get_tree().physics_frame
		highest = maxf(highest, car.global_position.y)
		guard += 1
	var rise: float = ramp.length * tan(deg_to_rad(ramp.angle_deg))
	gut.p("ramp rise %.2f m, car reached %.2f m" % [rise, highest])
	assert_lt(guard, 60 * 40, "the car crosses the whole ramp")
	assert_almost_eq(highest, rise, 0.25, "it climbs to the top")
	assert_signal_not_emitted(car, "crashed")
	assert_eq(car.damage, 0.0)
	assert_true(car.is_upright())
	assert_eq(car.wheels_on_ground(), 4)


func test_ramp_sides_are_fenced_so_the_car_cannot_mount_the_edge() -> void:
	var yard := TrainingYard.new()
	add_child_autofree(yard)
	yard.setup(ContentDB.get_doc("training_yard"))
	var ramp: Dictionary = yard.layout.ramps[0]
	var start := TrainingYard.pose_at(ramp.start, ramp.heading_deg, 0.05)
	# من الجانب، عمودياً على المنحدر، عند ربع طوله حيث الحافة منخفضة.
	var side := start * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-10.0, 0, ramp.length * 0.25))
	var car := _spawn("hatchback_auto", side)
	car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	await _frames(SETTLE_FRAMES)
	car.linear_velocity = car.global_basis.z * 3.0
	await _frames(240)
	assert_true(car.is_upright(), "the rail stops it instead of tipping it onto the edge")
	assert_eq(car.wheels_on_ground(), 4, "all wheels stay on the ground")
	assert_lt((start.affine_inverse() * car.global_position).x, -3.0, "it never gets onto the ramp")


func test_park_holds_on_a_hill_without_the_handbrake() -> void:
	var car := _spawn("hatchback_auto", _ramp(8.0))
	car.drivetrain.selector = Drivetrain.Selector.PARK
	await _frames(90)
	var held_at := car.global_position
	await _frames(180)
	assert_lt(car.global_position.distance_to(held_at), 0.05)


func test_hitting_a_wall_reports_a_crash_and_damages_the_car() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10, 3, 1)
	shape.shape = box
	wall.add_child(shape)
	add_child_autofree(wall)
	wall.global_position = Vector3(0, 1.5, 12)
	var car := _spawn("hatchback_auto")
	watch_signals(car)
	car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	await _frames(SETTLE_FRAMES)
	car.linear_velocity = car.global_basis.z * 40.0 * KMH
	await _frames(120)
	assert_signal_emitted(car, "crashed")
	assert_gt(car.damage, 0.2)
	assert_lt(car.speed_kmh(), 10.0, "the wall stopped it")


func test_manual_car_stalls_when_the_clutch_is_dumped() -> void:
	var car := _spawn("sedan_manual")
	await _frames(SETTLE_FRAMES)
	car.input.clutch = 1.0
	assert_eq(car.toggle_engine(), "")
	car.drivetrain.request_manual_gear(1, 1.0, 0.0)
	car.input.clutch = 0.0
	await _frames(60)
	assert_true(car.drivetrain.stalled)
	assert_true(DashboardLogic.compute(car.dashboard_state())["oil"], "oil light shows after the stall")


func test_engine_cannot_be_switched_off_while_moving() -> void:
	var car := _spawn("hatchback_auto")
	await _frames(SETTLE_FRAMES)
	car.drivetrain.start_engine()
	car.drivetrain.request_selector(Drivetrain.Selector.DRIVE, 0.0)
	car.input.throttle = 0.6
	await _frames(180)
	assert_eq(car.toggle_engine(), "HINT_STOP_BEFORE_ENGINE_OFF")
	assert_true(car.drivetrain.engine_running)


func test_reset_restores_a_clean_parked_car() -> void:
	var car := _spawn("hatchback_auto")
	await _frames(SETTLE_FRAMES)
	car.drivetrain.start_engine()
	car.damage = 0.7
	car.controls.seatbelt = true
	car.reset_to(Transform3D(Basis(), Vector3(5, 0.05, 5)))
	assert_eq(car.damage, 0.0)
	assert_false(car.drivetrain.engine_running)
	assert_true(car.controls.handbrake)
	assert_false(car.controls.seatbelt)
