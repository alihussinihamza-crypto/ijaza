extends GutTest
## فحص ما قبل الانطلاق وأضواء التحذير.

const Step := PreDriveChecklist.Step


func test_all_steps_in_order_is_perfect() -> void:
	var checklist := PreDriveChecklist.new()
	for step in PreDriveChecklist.ORDER:
		checklist.mark(step)
	var result := checklist.on_moved()
	assert_true(result.perfect)
	assert_eq(result.done, 7)
	assert_eq(result.missed, [])
	assert_eq(result.out_of_order, [])


func test_moving_off_early_reports_what_was_missed() -> void:
	var checklist := PreDriveChecklist.new()
	checklist.mark(Step.ENGINE)
	checklist.mark(Step.HANDBRAKE)
	var result := checklist.on_moved()
	assert_false(result.perfect)
	assert_eq(result.done, 2)
	assert_eq(result.missed, [Step.ADJUST, Step.SEATBELT, Step.WARNING_LIGHTS, Step.SIGNAL, Step.MIRROR])


func test_steps_done_late_are_reported_out_of_order() -> void:
	var checklist := PreDriveChecklist.new()
	checklist.mark(Step.ADJUST)
	checklist.mark(Step.ENGINE)
	checklist.mark(Step.SEATBELT)
	for step in [Step.WARNING_LIGHTS, Step.SIGNAL, Step.MIRROR, Step.HANDBRAKE]:
		checklist.mark(step)
	var result := checklist.on_moved()
	assert_eq(result.missed, [])
	assert_eq(result.out_of_order, [Step.SEATBELT], "the belt came after the engine")
	assert_false(result.perfect)


func test_repeats_and_steps_after_moving_do_not_count() -> void:
	var checklist := PreDriveChecklist.new()
	watch_signals(checklist)
	checklist.mark(Step.SEATBELT)
	checklist.mark(Step.SEATBELT)
	assert_signal_emit_count(checklist, "step_done", 1)
	checklist.on_moved()
	checklist.mark(Step.ENGINE)
	assert_false(checklist.is_done(Step.ENGINE))
	assert_eq(checklist.on_moved().done, 1, "the result is fixed at the first move")
	assert_signal_emit_count(checklist, "finished", 1)


func test_a_step_can_be_undone_before_moving() -> void:
	var checklist := PreDriveChecklist.new()
	checklist.mark(Step.SEATBELT)
	checklist.unmark(Step.SEATBELT)
	assert_false(checklist.is_done(Step.SEATBELT))
	assert_eq(checklist.on_moved().missed.size(), 7)


func test_every_step_has_a_label_key() -> void:
	for step in PreDriveChecklist.ORDER:
		assert_true(PreDriveChecklist.LABEL_KEYS.has(step))
		assert_ne(tr(PreDriveChecklist.LABEL_KEYS[step]), PreDriveChecklist.LABEL_KEYS[step], "translated")


func _state(overrides: Dictionary = {}) -> Dictionary:
	var state := {
		"engine_running": true, "stalled": false, "seconds_since_start": 10.0,
		"handbrake": false, "seatbelt": true, "high_beam": false, "door_open": false,
		"fuel_fraction": 0.8, "coolant_c": 90.0, "damage": 0.0,
	}
	state.merge(overrides, true)
	return state


func test_dashboard_is_dark_with_the_engine_off() -> void:
	var lights := DashboardLogic.compute(_state({"engine_running": false, "handbrake": true, "seatbelt": false}))
	for id in DashboardLogic.LIGHT_IDS:
		assert_false(lights[id], "%s is off" % id)


func test_all_lights_show_during_the_bulb_check_then_clear() -> void:
	var checking := DashboardLogic.compute(_state({"seconds_since_start": 0.5}))
	for id in DashboardLogic.LIGHT_IDS:
		assert_true(checking[id], "%s lit during the bulb check" % id)
	assert_false(DashboardLogic.bulb_check_done(_state({"seconds_since_start": 0.5})))
	var after := DashboardLogic.compute(_state())
	for id in DashboardLogic.LIGHT_IDS:
		assert_false(after[id], "%s clear in normal driving" % id)
	assert_true(DashboardLogic.bulb_check_done(_state()))


func test_each_warning_lights_for_its_own_cause() -> void:
	var causes := {
		"handbrake": {"handbrake": true},
		"seatbelt": {"seatbelt": false},
		"high_beam": {"high_beam": true},
		"doors": {"door_open": true},
		"fuel": {"fuel_fraction": 0.05},
		"temperature": {"coolant_c": 120.0},
		"engine": {"damage": 0.5},
	}
	for id: String in causes:
		var lights := DashboardLogic.compute(_state(causes[id]))
		for other in DashboardLogic.LIGHT_IDS:
			assert_eq(lights[other], other == id, "%s when cause is %s" % [other, id])


func test_a_stalled_engine_shows_oil_and_battery() -> void:
	var lights := DashboardLogic.compute(_state({"engine_running": false, "stalled": true}))
	assert_true(lights["oil"])
	assert_true(lights["battery"])
	assert_false(lights["engine"])


func test_every_warning_light_has_an_explanation_card() -> void:
	var cards := {}
	for record: Dictionary in ContentDB.get_records("dashboard_lights"):
		cards[record.id] = record
	for id in DashboardLogic.LIGHT_IDS:
		assert_true(cards.has(id), "card for %s" % id)
		for field in ["name", "meaning", "action"]:
			assert_false(str(cards[id].get(field, {}).get("ar", "")).is_empty(), "%s.%s in Arabic" % [id, field])
