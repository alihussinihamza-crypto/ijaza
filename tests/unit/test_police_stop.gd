extends GutTest
## تسلسل إيقاف رجل المرور وسجل السائق.

const STEP := 0.1
const ENFORCEMENT := {
	"flee_after_s": 35.0, "flee_after_m": 350.0, "officer_walk_s": 4.0,
	"serious_tier": "25-1", "suspend_after_serious": 3, "starting_balance_iqd": 1000000,
}

var _stop: PoliceStop
var _events: Array = []


func before_each() -> void:
	_stop = PoliceStop.new(ENFORCEMENT)
	_events = []
	_stop.ordered.connect(func() -> void: _events.append("ordered"))
	_stop.pulled_over.connect(func(_notes: Array) -> void: _events.append("pulled_over"))
	_stop.card_requested.connect(func() -> void: _events.append("card"))
	_stop.fled.connect(func() -> void: _events.append("fled"))
	_stop.finished.connect(func(outcome: String) -> void: _events.append(outcome))


func _context(speed: float, x: float, extra: Dictionary = {}) -> Dictionary:
	var context := {"speed": speed, "position": Vector2(x, 0.0), "handbrake": false,
		"in_lane": false, "right_signal": false, "window_open": false}
	context.merge(extra, true)
	return context


## يقود اللاعب ثم يقف. يعيد موضع الوقوف.
func _pull_over(extra: Dictionary = {}) -> float:
	var x := 0.0
	for i in 30:
		x += 8.0 * STEP
		_stop.step(STEP, _context(8.0, x, extra))
	for i in 12:
		_stop.step(STEP, _context(0.0, x, extra))
	return x


func _wait_for_officer(x: float, extra: Dictionary = {}) -> void:
	for i in 41:
		_stop.step(STEP, _context(0.0, x, extra))


func test_the_full_stop_runs_from_order_to_release() -> void:
	assert_true(_stop.order(["speeding"]))
	assert_eq(_stop.state, PoliceStop.State.ORDERED)
	assert_true(_stop.requires_stop())
	var good := {"right_signal": true, "handbrake": true, "window_open": true}
	var x := _pull_over(good)
	assert_eq(_stop.state, PoliceStop.State.OFFICER_WALKING)
	_wait_for_officer(x, good)
	assert_eq(_stop.state, PoliceStop.State.TALKING)
	assert_eq(_stop.line, PoliceStop.LINE_GREETING)
	_stop.advance()
	assert_eq(_stop.line, PoliceStop.LINE_DOCUMENTS, "the window is already down")
	_stop.advance()
	assert_eq(_stop.line, PoliceStop.LINE_EXPLAIN)
	_stop.advance()
	assert_eq(_stop.state, PoliceStop.State.CARD)
	_stop.close_card(false)
	assert_eq(_stop.line, PoliceStop.LINE_FAREWELL)
	_stop.advance()
	assert_eq(_stop.state, PoliceStop.State.IDLE)
	assert_eq(_events, ["ordered", "pulled_over", "card", PoliceStop.OUTCOME_RELEASED])
	assert_eq(_stop.notes, [] as Array[String], "a correct stop earns no remarks")


func test_the_officer_does_not_get_out_until_the_patrol_has_parked() -> void:
	_stop.order(["speeding"])
	var x := _pull_over({"officer_ready": false})
	assert_eq(_stop.state, PoliceStop.State.OFFICER_WALKING)
	_wait_for_officer(x, {"officer_ready": false})
	assert_eq(_stop.state, PoliceStop.State.OFFICER_WALKING, "still in the patrol while it rolls up")
	assert_eq(_stop.walk_fraction(), 0.0)
	_wait_for_officer(x, {"officer_ready": true})
	assert_eq(_stop.state, PoliceStop.State.TALKING)


func test_driving_off_after_the_farewell_is_not_fleeing() -> void:
	_stop.order(["speeding"])
	var good := {"right_signal": true, "handbrake": true, "window_open": true}
	var x := _pull_over(good)
	_wait_for_officer(x, good)
	_stop.advance()
	_stop.advance()
	_stop.advance()
	assert_eq(_stop.state, PoliceStop.State.CARD)
	_stop.close_card(false)
	assert_eq(_stop.state, PoliceStop.State.CLOSING)
	# لم يضغط زر الشكر، وتحرك.
	for i in 30:
		x += 5.0 * STEP
		_stop.step(STEP, _context(5.0, x, good))
	assert_false(_events.has("fled"), "he was already let go")
	assert_has(_events, PoliceStop.OUTCOME_RELEASED)
	assert_eq(_stop.state, PoliceStop.State.IDLE)


func test_an_order_received_while_standing_brings_no_remarks_about_pulling_over() -> void:
	_stop.order(["speeding"])
	# واقف عند إشارة حمراء في مساره حين جاءه الأمر.
	for i in 15:
		_stop.step(STEP, _context(0.0, 0.0, {"in_lane": true}))
	assert_eq(_stop.state, PoliceStop.State.OFFICER_WALKING)
	assert_eq(_stop.notes, [] as Array[String], "he never had the chance to signal and move over")


func test_the_way_the_player_stops_is_assessed() -> void:
	_stop.order(["red_light"])
	var x := _pull_over({"in_lane": true})
	assert_has(_stop.notes, "pull_over_no_signal")
	assert_has(_stop.notes, "pull_over_in_lane")
	_wait_for_officer(x)
	assert_has(_stop.notes, "pull_over_no_handbrake")


func test_hazard_lights_or_a_right_signal_at_any_moment_count_as_signalling() -> void:
	_stop.order(["red_light"])
	_stop.step(STEP, _context(8.0, 1.0, {"right_signal": true}))
	_pull_over()
	assert_does_not_have(_stop.notes, "pull_over_no_signal")


func test_the_officer_waits_for_the_window_before_asking_for_documents() -> void:
	_stop.order(["no_seatbelt"])
	var x := _pull_over()
	_wait_for_officer(x)
	_stop.advance(false)
	assert_eq(_stop.line, PoliceStop.LINE_WINDOW)
	_stop.advance(false)
	assert_eq(_stop.line, PoliceStop.LINE_WINDOW, "still closed")
	_stop.advance(true)
	assert_eq(_stop.line, PoliceStop.LINE_DOCUMENTS)


func test_not_stopping_in_time_or_distance_is_fleeing() -> void:
	_stop.order(["speeding"])
	var x := 0.0
	for i in 360:
		x += 5.0 * STEP
		_stop.step(STEP, _context(5.0, x))
	assert_eq(_events, ["ordered", "fled"], "36 seconds without stopping")
	assert_eq(_stop.state, PoliceStop.State.IDLE)
	_events.clear()
	_stop.order(["speeding"])
	x = 0.0
	for i in 150:
		x += 25.0 * STEP
		_stop.step(STEP, _context(25.0, x))
	assert_eq(_events, ["ordered", "fled"], "375 metres without stopping")


func test_driving_off_while_the_officer_is_there_is_fleeing() -> void:
	_stop.order(["speeding"])
	var x := _pull_over()
	_stop.step(STEP, _context(4.0, x + 7.0))
	assert_eq(_events, ["ordered", "pulled_over", "fled"])
	_events.clear()
	_stop.order(["speeding"])
	x = _pull_over()
	_wait_for_officer(x)
	_stop.step(STEP, _context(0.5, x + 2.0))
	assert_eq(_stop.state, PoliceStop.State.TALKING, "rolling a little is not fleeing")
	_stop.step(STEP, _context(4.0, x + 7.0))
	assert_has(_events, "fled")


func test_violations_before_the_officer_arrives_join_the_same_stop() -> void:
	_stop.order(["speeding"])
	assert_true(_stop.add_violation("red_light"))
	assert_false(_stop.add_violation("speeding"), "one fine per rule per stop")
	var x := _pull_over()
	_wait_for_officer(x)
	assert_false(_stop.add_violation("phone_use"), "the officer is already at the window")
	assert_eq(_stop.violations, ["speeding", "red_light"] as Array[String])
	assert_false(_stop.order(["wrong_way"]), "one stop at a time")


func test_a_grave_violation_ends_with_the_car_impounded() -> void:
	_stop.order(["reckless_driving"])
	var x := _pull_over()
	_wait_for_officer(x, {"window_open": true})
	_stop.advance()
	_stop.advance()
	_stop.advance()
	_stop.close_card(true)
	assert_eq(_stop.line, PoliceStop.LINE_IMPOUND)
	_stop.advance()
	assert_eq(_events.back(), PoliceStop.OUTCOME_IMPOUND)


# --- سجل السائق ----------------------------------------------------------------

func _rule(id: String) -> Dictionary:
	return ContentDB.find_record("rules", id)


func _add(record: DriverRecord, rule_id: String, source: String = DriverRecord.SOURCE_OFFICER) -> Dictionary:
	var rule := _rule(rule_id)
	return record.add_violation(rule, ContentDB.find_record("violations", rule.violation_id), source, "residential", "2026-11-30")


func test_a_fine_is_taken_from_the_balance_and_listed() -> void:
	var record := DriverRecord.new(ENFORCEMENT)
	var entry := _add(record, "no_seatbelt")
	var fine := int(ContentDB.find_record("violations", "no_seatbelt").fine_iqd)
	assert_eq(entry.fine_iqd, fine, "the amount comes from violations.json, never from code")
	assert_eq(record.balance_iqd, 1000000 - fine)
	assert_eq(record.entries.size(), 1)
	assert_eq(record.total_fines_iqd(), fine)


func test_three_grave_violations_suspend_the_licence_until_it_is_lifted() -> void:
	var record := DriverRecord.new(ENFORCEMENT)
	_add(record, "no_seatbelt")
	_add(record, "speeding")
	_add(record, "red_light", DriverRecord.SOURCE_CAMERA)
	assert_false(record.suspended, "two grave ones and a light one")
	_add(record, "wrong_way")
	assert_true(record.suspended)
	record.lift_suspension()
	assert_false(record.suspended)
	_add(record, "speeding")
	assert_false(record.suspended, "the count starts again after the licence is restored")


func test_fleeing_counts_as_the_gravest_violation() -> void:
	assert_true(_rule("fleeing_police").get("gravest", false))
	var record := DriverRecord.new(ENFORCEMENT)
	_add(record, "fleeing_police")
	assert_eq(record.serious_since_lift, 1)


func test_weak_points_are_the_most_repeated_mistakes() -> void:
	var record := DriverRecord.new(ENFORCEMENT)
	for i in 3:
		_add(record, "no_signal")
	_add(record, "no_seatbelt")
	for i in 5:
		record.add_note("tailgating")
	var weak := record.weak_points(2)
	assert_eq(weak[0].id, "tailgating")
	assert_eq(weak[0].kind, "note")
	assert_eq(weak[1].id, "no_signal")
	assert_eq(weak[1].count, 3)


func test_the_record_survives_saving_and_loading() -> void:
	var original_path := DriverRecord.save_path
	DriverRecord.save_path = "user://test_driver_record.json"
	var record := DriverRecord.new(ENFORCEMENT)
	_add(record, "speeding")
	record.add_note("harsh_braking")
	record.accidents = 2
	record.drive_seconds = 754.5
	record.clean_points = 40
	record.save()
	var loaded := DriverRecord.load_saved(ENFORCEMENT)
	assert_eq(loaded.to_dict(), record.to_dict())
	assert_eq(typeof(loaded.entries[0].fine_iqd), TYPE_INT)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DriverRecord.save_path))
	var fresh := DriverRecord.load_saved(ENFORCEMENT)
	assert_eq(fresh.balance_iqd, 1000000, "no file: a new record with the starting balance")
	DriverRecord.save_path = original_path
