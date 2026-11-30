extends GutTest
## الحكم على الركن هندسياً.

const CAR := Vector2(1.62, 3.7)
const Status := ParkingJudge.Status

var _bay := {"center": [10.0, 20.0], "size": [2.6, 5.2], "heading_deg": 0, "either_direction": false}


func _judge(center: Vector2, heading_deg: float, speed: float = 0.0, secured: bool = true, bay: Dictionary = _bay) -> Dictionary:
	return ParkingJudge.judge(bay, center, deg_to_rad(heading_deg), CAR, speed, secured)


func test_centred_and_straight_is_parked() -> void:
	var result := _judge(Vector2(10, 20), 0)
	assert_eq(result.status, Status.PARKED)
	assert_almost_eq(result.angle_error_deg, 0.0, 0.01)
	assert_almost_eq(result.offset_m, 0.0, 0.01)


func test_still_rolling_or_unsecured_is_only_inside() -> void:
	assert_eq(_judge(Vector2(10, 20), 0, 1.0).status, Status.INSIDE, "still moving")
	assert_eq(_judge(Vector2(10, 20), 0, 0.0, false).status, Status.INSIDE, "no handbrake and not in P")


func test_a_wheel_over_the_line_is_outside() -> void:
	assert_eq(_judge(Vector2(10.6, 20), 0).status, Status.OUTSIDE, "0.6 m to the side crosses the line")
	assert_eq(_judge(Vector2(10.4, 20), 0).status, Status.PARKED, "0.4 m to the side still fits")
	assert_eq(_judge(Vector2(10, 21.0), 0).status, Status.OUTSIDE, "1 m too far forward")


func test_a_crooked_car_does_not_fit() -> void:
	assert_eq(_judge(Vector2(10, 20), 5).status, Status.PARKED)
	assert_eq(_judge(Vector2(10, 20), 25).status, Status.OUTSIDE)
	assert_almost_eq(_judge(Vector2(10, 20), 5).angle_error_deg, 5.0, 0.01)


func test_direction_matters_only_when_the_bay_says_so() -> void:
	assert_eq(_judge(Vector2(10, 20), 180).status, Status.INSIDE, "facing the wrong way in a one-way bay")
	var either := _bay.duplicate()
	either.either_direction = true
	var result := _judge(Vector2(10, 20), 180, 0.0, true, either)
	assert_eq(result.status, Status.PARKED)
	assert_almost_eq(result.angle_error_deg, 0.0, 0.01)


func test_rotated_bay_uses_its_own_axes() -> void:
	var sideways := {"center": [0.0, 0.0], "size": [2.6, 5.2], "heading_deg": 90, "either_direction": false}
	assert_eq(_judge(Vector2.ZERO, 90, 0.0, true, sideways).status, Status.PARKED)
	assert_eq(_judge(Vector2.ZERO, 0, 0.0, true, sideways).status, Status.OUTSIDE)


func test_heading_convention_matches_the_car() -> void:
	var corners := ParkingJudge.corners(Vector2.ZERO, 0.0, CAR)
	var max_z := -INF
	for corner in corners:
		max_z = maxf(max_z, corner.y)
	assert_almost_eq(max_z, CAR.y * 0.5, 0.001, "heading 0 points the car's length along +Z")
	var left_turn := ParkingJudge.to_local(Vector2(1, 0), 0.0)
	assert_almost_eq(left_turn.x, 1.0, 0.001, "+X is the bay's left at heading 0")


func test_every_yard_bay_has_room_for_the_starter_car() -> void:
	var yard := ContentDB.get_doc("training_yard")
	assert_gt(yard.bays.size(), 2)
	for bay: Dictionary in yard.bays:
		var center := Vector2(bay.center[0], bay.center[1])
		var result := ParkingJudge.judge(bay, center, deg_to_rad(bay.heading_deg), CAR, 0.0, true)
		assert_eq(result.status, Status.PARKED, "%s fits the hatchback" % bay.id)
		assert_false(str(bay.name.ar).is_empty())
