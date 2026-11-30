class_name ParkingJudge
extends RefCounted
## يحكم على الركن: هل السيارة كلها داخل الموقف، وكم انحرفت عن اتجاهه ومركزه.
## منطق هندسي خالص على المستوى الأفقي (x, z).

enum Status { OUTSIDE, INSIDE, PARKED }

const STOPPED_SPEED := 0.15


## bay: center [x, z]، size [العرض، الطول]، heading_deg، either_direction.
## يعيد: status، angle_error_deg، offset_m (بُعد مركز السيارة عن مركز الموقف).
static func judge(bay: Dictionary, car_center: Vector2, car_heading: float, car_size: Vector2, speed: float, secured: bool) -> Dictionary:
	var bay_center := Vector2(bay.center[0], bay.center[1])
	var bay_heading := deg_to_rad(bay.get("heading_deg", 0.0))
	var half := Vector2(bay.size[0], bay.size[1]) * 0.5

	var inside := true
	for corner in corners(car_center, car_heading, car_size):
		var local := to_local(corner - bay_center, bay_heading)
		if absf(local.x) > half.x or absf(local.y) > half.y:
			inside = false
			break

	var error := absf(angle_difference(bay_heading, car_heading))
	if bay.get("either_direction", false):
		error = minf(error, PI - error)
	var result := {
		"status": Status.OUTSIDE,
		"angle_error_deg": rad_to_deg(error),
		"offset_m": car_center.distance_to(bay_center),
	}
	if inside:
		var facing_ok: bool = bay.get("either_direction", false) or error < PI * 0.5
		if facing_ok and absf(speed) < STOPPED_SPEED and secured:
			result.status = Status.PARKED
		else:
			result.status = Status.INSIDE
	return result


## أركان السيارة الأربعة. الاتجاه 0 يواجه +Z ويزيد بالدوران يساراً (نحو +X).
static func corners(center: Vector2, heading: float, size: Vector2) -> Array[Vector2]:
	var forward := Vector2(sin(heading), cos(heading))
	var left := Vector2(cos(heading), -sin(heading))
	var result: Array[Vector2] = []
	for side: float in [-0.5, 0.5]:
		for end: float in [-0.5, 0.5]:
			result.append(center + left * size.x * side + forward * size.y * end)
	return result


## يحوّل متجهاً إلى إحداثيات الموقف: x عبر العرض، y على الطول.
static func to_local(offset: Vector2, heading: float) -> Vector2:
	var forward := Vector2(sin(heading), cos(heading))
	var left := Vector2(cos(heading), -sin(heading))
	return Vector2(offset.dot(left), offset.dot(forward))
