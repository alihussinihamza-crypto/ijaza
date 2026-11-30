extends GutTest
## المحرك والناقل والقابض: منطق خالص يُختبَر على كتلة نقطية بلا فيزياء.

const STEP := 1.0 / 60.0
const MAX_GRIP_ACCEL := 0.7 * 9.81

var _hatch: Dictionary
var _sedan: Dictionary


func before_all() -> void:
	for record: Dictionary in ContentDB.get_records("vehicles"):
		if record.id == "hatchback_auto":
			_hatch = record
		elif record.id == "sedan_manual":
			_sedan = record


## يحاكي السيارة ككتلة نقطية. throttle و clutch دالتان في الزمن. يعيد السرعة النهائية.
func _simulate(train: Drivetrain, mass: float, seconds: float, throttle: Callable, clutch: Callable, speed: float = 0.0) -> float:
	var time := 0.0
	while time < seconds:
		train.step(STEP, throttle.call(time), clutch.call(time), speed)
		var accel := (train.drive_force - signf(speed) * train.engine_brake_force) / mass
		speed += clampf(accel, -MAX_GRIP_ACCEL, MAX_GRIP_ACCEL) * STEP
		time += STEP
	return speed


func _constant(value: float) -> Callable:
	return func(_time: float) -> float: return value


func _running_auto() -> Drivetrain:
	var train := Drivetrain.new(_hatch)
	train.start_engine()
	return train


func _running_manual() -> Drivetrain:
	var train := Drivetrain.new(_sedan)
	train.start_engine(1.0)
	return train


func test_torque_curve_interpolates_and_clamps() -> void:
	var train := Drivetrain.new(_hatch)
	assert_eq(train.torque_at(100.0), 72.0, "below the curve uses the first point")
	assert_eq(train.torque_at(2000.0), 96.0)
	assert_almost_eq(train.torque_at(2750.0), 101.0, 0.01, "halfway between 2000 and 3500")
	assert_eq(train.torque_at(9000.0), 80.0, "above the curve uses the last point")


func test_engine_off_gives_no_drive() -> void:
	var train := Drivetrain.new(_hatch)
	train.selector = Drivetrain.Selector.DRIVE
	train.step(STEP, 1.0, 0.0, 0.0)
	assert_eq(train.drive_force, 0.0)
	assert_false(train.engine_running)


func test_automatic_starts_only_in_park_or_neutral() -> void:
	var train := Drivetrain.new(_hatch)
	train.selector = Drivetrain.Selector.DRIVE
	assert_eq(train.start_engine(), "HINT_START_NEEDS_PARK")
	assert_false(train.engine_running)
	train.selector = Drivetrain.Selector.NEUTRAL
	assert_eq(train.start_engine(), "")
	assert_true(train.engine_running)
	assert_eq(train.rpm, train.idle_rpm)


func test_park_and_neutral_give_no_drive_even_at_full_throttle() -> void:
	var train := _running_auto()
	for selector in [Drivetrain.Selector.PARK, Drivetrain.Selector.NEUTRAL]:
		train.selector = selector
		train.step(STEP, 1.0, 0.0, 0.0)
		assert_eq(train.drive_force, 0.0)
	assert_gt(train.rpm, train.idle_rpm, "the engine still revs freely")


func test_automatic_creeps_forward_in_drive_and_backward_in_reverse() -> void:
	var train := _running_auto()
	train.request_selector(Drivetrain.Selector.DRIVE, 0.0)
	var speed := _simulate(train, _hatch.mass_kg, 6.0, _constant(0.0), _constant(0.0))
	assert_between(speed * 3.6, 3.0, 8.0, "creep settles at walking pace (km/h)")
	train = _running_auto()
	train.request_selector(Drivetrain.Selector.REVERSE, 0.0)
	speed = _simulate(train, _hatch.mass_kg, 6.0, _constant(0.0), _constant(0.0))
	assert_between(speed * 3.6, -8.0, -3.0, "reverse creeps backward")


func test_automatic_shifts_up_under_throttle_and_reaches_road_speed() -> void:
	var train := _running_auto()
	train.request_selector(Drivetrain.Selector.DRIVE, 0.0)
	var speed := _simulate(train, _hatch.mass_kg, 25.0, _constant(1.0), _constant(0.0))
	assert_gt(train.auto_gear, 2, "has shifted beyond second gear")
	assert_gt(speed * 3.6, 100.0, "reaches 100 km/h within 25 s on a point mass with no drag")
	assert_lte(train.rpm, train.redline_rpm)


func test_automatic_shifts_down_when_slowing() -> void:
	var train := _running_auto()
	train.request_selector(Drivetrain.Selector.DRIVE, 0.0)
	_simulate(train, _hatch.mass_kg, 20.0, _constant(1.0), _constant(0.0))
	var top_gear := train.auto_gear
	var time := 0.0
	var speed := 2.0
	while time < 5.0:
		train.step(STEP, 0.0, 0.0, speed)
		time += STEP
	assert_lt(train.auto_gear, top_gear)
	assert_eq(train.auto_gear, 1)


func test_selector_refuses_park_and_reverse_while_moving() -> void:
	var train := _running_auto()
	train.request_selector(Drivetrain.Selector.DRIVE, 0.0)
	assert_eq(train.request_selector(Drivetrain.Selector.PARK, 10.0), "HINT_STOP_BEFORE_PARK")
	assert_eq(train.request_selector(Drivetrain.Selector.REVERSE, 10.0), "HINT_STOP_BEFORE_REVERSE")
	assert_eq(train.selector, Drivetrain.Selector.DRIVE)
	assert_eq(train.request_selector(Drivetrain.Selector.REVERSE, 0.2), "")
	assert_eq(train.selector, Drivetrain.Selector.REVERSE)
	assert_eq(train.request_selector(Drivetrain.Selector.DRIVE, -5.0), "HINT_STOP_BEFORE_DRIVE")


func test_gear_labels() -> void:
	var auto := Drivetrain.new(_hatch)
	assert_eq(auto.gear_label(), "P")
	auto.selector = Drivetrain.Selector.DRIVE
	assert_eq(auto.gear_label(), "D")
	var manual := Drivetrain.new(_sedan)
	assert_eq(manual.gear_label(), "N")
	manual.manual_gear = Drivetrain.MANUAL_REVERSE
	assert_eq(manual.gear_label(), "R")
	manual.manual_gear = 3
	assert_eq(manual.gear_label(), "3")


func test_clutch_pedal_maps_to_engagement() -> void:
	assert_eq(Drivetrain.clutch_engagement(1.0), 0.0, "pedal down: disengaged")
	assert_eq(Drivetrain.clutch_engagement(0.75), 0.0, "bite point not reached yet")
	assert_almost_eq(Drivetrain.clutch_engagement(0.5), 0.5, 0.001)
	assert_eq(Drivetrain.clutch_engagement(0.0), 1.0, "pedal up: fully engaged")


func test_manual_start_in_gear_needs_the_clutch() -> void:
	var train := Drivetrain.new(_sedan)
	train.manual_gear = 1
	assert_eq(train.start_engine(0.0), "HINT_START_NEEDS_CLUTCH")
	assert_eq(train.start_engine(1.0), "")
	assert_true(train.engine_running)


func test_manual_gear_change_needs_the_clutch() -> void:
	var train := _running_manual()
	assert_eq(train.request_manual_gear(1, 0.0, 0.0), "HINT_PRESS_CLUTCH")
	assert_eq(train.manual_gear, Drivetrain.MANUAL_NEUTRAL)
	assert_eq(train.request_manual_gear(1, 1.0, 0.0), "")
	assert_eq(train.manual_gear, 1)
	assert_eq(train.request_manual_gear(Drivetrain.MANUAL_REVERSE, 1.0, 8.0), "HINT_STOP_BEFORE_REVERSE")
	assert_eq(train.request_manual_gear(Drivetrain.MANUAL_NEUTRAL, 0.0, 8.0), "", "neutral never needs the clutch")


func test_dumping_the_clutch_at_a_standstill_without_throttle_stalls() -> void:
	var train := _running_manual()
	train.request_manual_gear(1, 1.0, 0.0)
	var speed := _simulate(train, _sedan.mass_kg, 1.0, _constant(0.0), _constant(0.0))
	assert_false(train.engine_running)
	assert_true(train.stalled)
	assert_lt(speed, 0.5, "the car barely moved")


func test_holding_the_bite_point_moves_off_without_throttle_or_stall() -> void:
	var train := _running_manual()
	train.request_manual_gear(1, 1.0, 0.0)
	# القابض عند نقطة التعشيق ثانيتين، ثم يُرفع تماماً.
	var clutch := func(time: float) -> float: return 0.68 if time < 2.0 else 0.0
	var speed := _simulate(train, _sedan.mass_kg, 5.0, _constant(0.0), clutch)
	assert_true(train.engine_running, "patient clutch control does not stall")
	assert_between(speed * 3.6, 3.0, 12.0, "idles along in first gear (km/h)")


func test_throttle_with_a_one_second_release_moves_off_without_stall() -> void:
	var train := _running_manual()
	train.request_manual_gear(1, 1.0, 0.0)
	var clutch := func(time: float) -> float: return maxf(1.0 - time, 0.0)
	var speed := _simulate(train, _sedan.mass_kg, 4.0, _constant(0.4), clutch)
	assert_true(train.engine_running)
	assert_gt(speed * 3.6, 15.0)
	assert_true(train.clutch_locked)


func test_braking_to_a_stop_in_gear_without_the_clutch_stalls() -> void:
	var train := _running_manual()
	train.request_manual_gear(2, 1.0, 0.0)
	train.clutch_locked = true
	train.step(STEP, 0.0, 0.0, 8.0)
	assert_true(train.engine_running, "fine at 8 m/s in second")
	train.step(STEP, 0.0, 0.0, 0.5)
	assert_true(train.stalled, "nearly stopped in second gear with the clutch up")


func test_stalled_manual_car_is_held_by_engine_compression() -> void:
	var train := _running_manual()
	train.request_manual_gear(1, 1.0, 0.0)
	_simulate(train, _sedan.mass_kg, 1.0, _constant(0.0), _constant(0.0))
	train.step(STEP, 0.0, 0.0, 0.0)
	assert_gt(train.engine_brake_force, 0.0)
	assert_eq(train.drive_force, 0.0)


func test_engine_braking_when_coasting_in_gear() -> void:
	var train := _running_manual()
	train.request_manual_gear(3, 1.0, 20.0)
	train.clutch_locked = true
	train.step(STEP, 0.0, 0.0, 20.0)
	assert_eq(train.drive_force, 0.0)
	assert_gt(train.engine_brake_force, 0.0)


func test_fuel_burns_faster_under_load_and_engine_dies_when_empty() -> void:
	var idle := _running_auto()
	_simulate(idle, _hatch.mass_kg, 10.0, _constant(0.0), _constant(0.0))
	var idle_used := idle.fuel_tank_l - idle.fuel_l
	var loaded := _running_auto()
	loaded.request_selector(Drivetrain.Selector.DRIVE, 0.0)
	_simulate(loaded, _hatch.mass_kg, 10.0, _constant(1.0), _constant(0.0))
	var loaded_used := loaded.fuel_tank_l - loaded.fuel_l
	assert_gt(idle_used, 0.0)
	assert_gt(loaded_used, idle_used * 3.0)
	loaded.fuel_l = 0.0
	loaded.step(STEP, 1.0, 0.0, 10.0)
	assert_false(loaded.engine_running)
	assert_eq(loaded.start_engine(), "HINT_NO_FUEL")


func test_damage_reduces_drive_force() -> void:
	var healthy := _running_auto()
	healthy.request_selector(Drivetrain.Selector.DRIVE, 0.0)
	healthy.step(STEP, 1.0, 0.0, 10.0)
	var damaged := _running_auto()
	damaged.request_selector(Drivetrain.Selector.DRIVE, 0.0)
	damaged.health = 0.6
	damaged.step(STEP, 1.0, 0.0, 10.0)
	assert_lt(damaged.drive_force, healthy.drive_force)


func test_coolant_warms_toward_normal_while_running() -> void:
	var train := _running_auto()
	_simulate(train, _hatch.mass_kg, 240.0, _constant(0.0), _constant(0.0))
	assert_between(train.coolant_c, 70.0, Drivetrain.COOLANT_NORMAL_C)
