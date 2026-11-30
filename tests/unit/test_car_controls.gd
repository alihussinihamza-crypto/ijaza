extends GutTest
## أدوات السيارة: الإشارات وإطفاؤها التلقائي، المصابيح، الماسحات.

var _controls: CarControls


func before_each() -> void:
	_controls = CarControls.new()


func test_starts_parked_and_unbelted() -> void:
	assert_true(_controls.handbrake)
	assert_false(_controls.seatbelt)
	assert_eq(_controls.indicator, CarControls.Indicator.OFF)
	assert_eq(_controls.lights, CarControls.Lights.OFF)


func test_indicator_toggles_and_switches_sides() -> void:
	_controls.toggle_indicator(CarControls.Indicator.LEFT)
	assert_eq(_controls.indicator, CarControls.Indicator.LEFT)
	_controls.toggle_indicator(CarControls.Indicator.RIGHT)
	assert_eq(_controls.indicator, CarControls.Indicator.RIGHT)
	_controls.toggle_indicator(CarControls.Indicator.RIGHT)
	assert_eq(_controls.indicator, CarControls.Indicator.OFF)


func test_indicator_cancels_after_the_turn_is_completed() -> void:
	_controls.toggle_indicator(CarControls.Indicator.LEFT)
	_controls.update_steering(0.05)
	assert_eq(_controls.indicator, CarControls.Indicator.LEFT, "stays on before the turn")
	_controls.update_steering(0.6)
	assert_eq(_controls.indicator, CarControls.Indicator.LEFT, "stays on during the turn")
	_controls.update_steering(0.02)
	assert_eq(_controls.indicator, CarControls.Indicator.OFF, "cancels when the wheel returns")


func test_right_indicator_cancels_on_right_turns_only() -> void:
	_controls.toggle_indicator(CarControls.Indicator.RIGHT)
	_controls.update_steering(0.6)
	_controls.update_steering(0.0)
	assert_eq(_controls.indicator, CarControls.Indicator.RIGHT, "a left turn does not cancel it")
	_controls.update_steering(-0.6)
	_controls.update_steering(0.0)
	assert_eq(_controls.indicator, CarControls.Indicator.OFF)


func test_small_steering_corrections_do_not_cancel() -> void:
	_controls.toggle_indicator(CarControls.Indicator.LEFT)
	for steer in [0.1, 0.2, 0.0, 0.15, 0.0]:
		_controls.update_steering(steer)
	assert_eq(_controls.indicator, CarControls.Indicator.LEFT)


func test_lamps_blink_at_ninety_per_minute() -> void:
	_controls.toggle_indicator(CarControls.Indicator.LEFT)
	var flashes := 0
	var was_on := false
	for i in 600:
		_controls.advance(0.1)
		var on := _controls.left_lamp_on()
		if on and not was_on:
			flashes += 1
		was_on = on
		assert_false(_controls.right_lamp_on())
	assert_between(flashes, 88, 92, "about 90 flashes in 60 seconds")


func test_hazards_flash_both_sides_and_keep_the_indicator_setting() -> void:
	_controls.toggle_indicator(CarControls.Indicator.RIGHT)
	_controls.toggle_hazards()
	assert_true(_controls.left_lamp_on())
	assert_true(_controls.right_lamp_on())
	_controls.toggle_hazards()
	assert_eq(_controls.indicator, CarControls.Indicator.RIGHT)
	assert_false(_controls.left_lamp_on())


func test_lights_cycle_off_parking_low() -> void:
	_controls.cycle_lights()
	assert_eq(_controls.lights, CarControls.Lights.PARKING)
	_controls.cycle_lights()
	assert_eq(_controls.lights, CarControls.Lights.LOW)
	_controls.cycle_lights()
	assert_eq(_controls.lights, CarControls.Lights.OFF)


func test_high_beam_needs_low_beam_and_drops_with_it() -> void:
	assert_false(_controls.toggle_high_beam(), "refused with the lights off")
	assert_false(_controls.high_beam)
	_controls.cycle_lights()
	_controls.cycle_lights()
	assert_true(_controls.toggle_high_beam())
	assert_true(_controls.high_beam)
	_controls.cycle_lights()
	assert_false(_controls.high_beam, "switching the lights off drops the high beam")


func test_wipers_cycle_and_simple_toggles() -> void:
	_controls.cycle_wipers()
	assert_eq(_controls.wipers, CarControls.Wipers.SLOW)
	_controls.cycle_wipers()
	_controls.cycle_wipers()
	assert_eq(_controls.wipers, CarControls.Wipers.OFF)
	watch_signals(_controls)
	_controls.toggle(&"seatbelt")
	assert_true(_controls.seatbelt)
	_controls.toggle(&"handbrake")
	assert_false(_controls.handbrake)
	assert_signal_emit_count(_controls, "changed", 2)
