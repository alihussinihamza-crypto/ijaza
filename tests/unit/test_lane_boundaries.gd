extends GutTest
## لمس الخط الأصفر منطقاً خالصاً (LaneBoundaries على خطوط الساحة الحقيقية): عجلات سيارة على خط وسط المسار
## أو في وسط الممر لا تلمس شيئاً، وعجلة على الخط لمسة واحدة مهما ارتجفت عليه، والخط عند أفواه الموقفين العموديين
## وخطوط الصندوق ليست حدوداً.

const TRACK := 1.42
const WHEELBASE := 2.4

var _layout: Dictionary
var _course: YardCourse
var _lines: LaneBoundaries


func before_each() -> void:
	_layout = ContentDB.get_doc("training_yard")
	_course = YardCourse.new(_layout.course)
	_lines = LaneBoundaries.new(_layout.lines)


## العجلات الأربع لسيارة مركزها centre ومقدمتها نحو forward، مزاحة جانبياً side متراً إلى يسارها.
func _wheels(centre: Vector2, forward: Vector2, side: float = 0.0) -> PackedVector2Array:
	var f := forward.normalized()
	var left := Vector2(f.y, -f.x)
	var middle := centre + left * side
	var points := PackedVector2Array()
	for end: float in [1.0, -1.0]:
		for lateral: float in [1.0, -1.0]:
			points.append(middle + f * end * WHEELBASE * 0.5 + left * lateral * TRACK * 0.5)
	return points


func _point(s: float) -> Vector2:
	s = fposmod(s, _course.length)
	for i in _course.points.size():
		var end := _course.cumulative[i + 1] if i + 1 < _course.points.size() else _course.length
		if s <= end:
			var a := _course.points[i]
			var b := _course.points[(i + 1) % _course.points.size()]
			return a.lerp(b, (s - _course.cumulative[i]) / maxf(end - _course.cumulative[i], 0.0001))
	return _course.points[0]


func _bay(bay_id: String) -> Dictionary:
	for bay: Dictionary in _layout.bays:
		if bay.id == bay_id:
			return bay
	return {}


func test_only_the_lines_that_bound_the_ring_and_the_corridor_are_boundaries() -> void:
	assert_false(_lines.is_empty())
	var bounding := 0
	for line: Dictionary in _layout.lines:
		if bool(line.get("boundary", false)):
			bounding += 1
			assert_eq(str(line.color), "yellow", "the boundaries are the yellow lines")
		elif str(line.color) == "white":
			continue
	assert_eq(bounding, 4, "the ring's two edges (the inner one cut by the opening) and the corridor's two edges")


func test_a_car_on_the_centreline_touches_nothing_all_the_way_round() -> void:
	var s := 0.0
	while s < _course.length:
		var before := _lines.touches
		_lines.observe(_wheels(_point(s), _course.tangent_at(s)))
		assert_eq(_lines.touches, before, "wheels square on the centreline at %.1f m touch nothing" % s)
		assert_gt(_lines.clearance(_point(s)), 1.0, "the middle of the lane at %.1f m is far from the lines" % s)
		s += 0.5
	assert_eq(_lines.touches, 0)


func test_a_wheel_over_the_yellow_line_is_one_touch_however_long_it_stays() -> void:
	var s := 10.0
	var forward := _course.tangent_at(s)
	_lines.observe(_wheels(_point(s), forward))
	assert_eq(_lines.touches, 0)
	# الحافة على 1.8 م من خط الوسط ونصف عرضها 12 سم، والعجلة على 0.71 م من مركز السيارة ونصف عرضها 9 سم.
	_lines.observe(_wheels(_point(s), forward, 0.85))
	assert_eq(_lines.touches, 0, "close to the line but not on it")
	_lines.observe(_wheels(_point(s), forward, 0.95))
	assert_eq(_lines.touches, 1, "a tyre on the paint")
	assert_true(_lines.touching)
	for i in 10:
		_lines.observe(_wheels(_point(s), forward, 0.95 + 0.03 * (i % 2)))
	assert_eq(_lines.touches, 1, "jittering on the line is the same touch")
	_lines.observe(_wheels(_point(s), forward))
	_lines.observe(_wheels(_point(s), forward, -0.98))
	assert_eq(_lines.touches, 2, "back in the middle, then onto the other edge: a second touch")


func test_cutting_a_corner_touches_the_inner_line() -> void:
	# الزاوية الشمالية الشرقية: من منتصف الضلع الشرقي مباشرة إلى منتصف الضلع الشمالي.
	var from := _point(14.0)
	var to := _point(30.0)
	for i in 21:
		var at := from.lerp(to, i / 20.0)
		_lines.observe(_wheels(at, to - from))
	assert_gt(_lines.touches, 0, "the chord across the corner crosses the inner edge")


func test_parking_in_the_t_and_the_box_touches_no_boundary_but_the_stem_walls_are_one() -> void:
	var stem := _bay("reverse")
	var centre := Vector2(stem.center[0], stem.center[1])
	_lines.observe(_wheels(centre, Vector2(0, 1)))
	assert_eq(_lines.touches, 0, "square in the T")
	_lines.observe(_wheels(centre, Vector2(0, 1), 0.85))
	assert_eq(_lines.touches, 1, "a wheel on the side of the stem")
	var box := _bay("parallel")
	_lines.observe(_wheels(Vector2(box.center[0], box.center[1]), Vector2(-1, 0)))
	_lines.observe(_wheels(Vector2(box.center[0], box.center[1]) + Vector2(0, -1.6), Vector2(-1, 0)))
	assert_eq(_lines.touches, 1, "the box's lines are parking marks, judged by the bay, not lane boundaries")


func test_the_line_across_the_mouths_of_the_perpendicular_bays_is_crossed_freely() -> void:
	var bay := _bay("perpendicular")
	var centre := Vector2(bay.center[0], bay.center[1])
	for i in 30:
		_lines.observe(_wheels(centre + Vector2(0, -4.0 + 0.14 * i), Vector2(0, 1)))
	assert_eq(_lines.touches, 0)


func test_a_car_put_down_on_a_line_by_a_rescue_is_not_charged_until_it_drives_off_it() -> void:
	var s := 10.0
	var forward := _course.tangent_at(s)
	_lines.forget()
	_lines.observe(_wheels(_point(s), forward, 0.95))
	assert_eq(_lines.touches, 0)
	_lines.observe(_wheels(_point(s), forward))
	_lines.observe(_wheels(_point(s), forward, 0.95))
	assert_eq(_lines.touches, 1)
