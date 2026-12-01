extends RefCounted
## سائق آلي للساحة: يقود سيارة اللاعب الحقيقية (مقود ودواسات) على خط وسط المسار المحيطي بتتبّع نقطة أمامه،
## ويقف حيث يُطلب منه (قبل خطوط التوقف، على المنحدر) ثم ينطلق. للاختبارات واللقطات.

const STOP_GAP := 0.25

var car: PlayerCar
## نسخة خاصة من هندسة المسار: لا تمس عدّادات الساحة.
var path: YardCourse
var cruise := 3.5
## بُعد النقطة التي يتبعها على خط الوسط (م). أبعد من ذلك يقطع الزوايا (لاختبار لمس الخط).
var lookahead := 3.2
## [{s (للمقدمة أو للمركز)، hold ثوانٍ، front}]: مواضع الوقوف بالترتيب.
var stops: Array[Dictionary] = []
## يتقدّم حتى يقطع هذه المسافة (م) ثم يقف. سالب: بلا حد.
var distance_limit := -1.0
var driven := 0.0
var finished := false
## ما فعله عند كل وقوف بعد إطلاق الفرامل: يضغط الوقود فوراً (true) أو يتركها لزحف الناقل.
var throttle_on_release := true

var _stop := 0
var _held := 0.0
var _last_s := -1.0


func _init(player_car: PlayerCar, course: Dictionary) -> void:
	car = player_car
	path = YardCourse.new(course)


## سائق ملتزم: حزام، محرك، D، وتحرير فرامل اليد.
func prepare() -> void:
	car.controls.seatbelt = true
	car.drivetrain.start_engine()
	car.drivetrain.selector = Drivetrain.Selector.DRIVE
	car.controls.handbrake = false


## يقف بمقدمته قبل خط التوقف ذي المعرّف.
func stop_before_line(line_id: String, hold: float = 1.0) -> void:
	for line: Dictionary in path.stop_lines:
		if line.id == line_id:
			stops.append({"s": float(line.s) - STOP_GAP, "hold": hold, "front": true})


## يقف بمركزه عند s.
func stop_at(s: float, hold: float) -> void:
	stops.append({"s": s, "hold": hold, "front": false})


func step(delta: float) -> void:
	var position := Vector2(car.global_position.x, car.global_position.z)
	var s := path.project(position).x
	if _last_s >= 0.0:
		driven += maxf(path.delta_s(s, _last_s), 0.0) if absf(path.delta_s(s, _last_s)) < 5.0 else 0.0
	_last_s = s
	var forward := Vector2(car.global_basis.z.x, car.global_basis.z.z)
	var left := Vector2(car.global_basis.x.x, car.global_basis.x.z)
	# المقود: تتبّع نقطة على خط الوسط أمام السيارة (pure pursuit).
	var target := _point_at(fposmod(s + lookahead, path.length))
	var to_target := target - position
	var alpha := atan2(to_target.dot(left), to_target.dot(forward))
	var angle := atan(2.0 * car.wheelbase * sin(alpha) / maxf(to_target.length(), 0.5))
	car.input.steer = clampf(angle / car.max_steer, -1.0, 1.0)

	var want := cruise
	if distance_limit >= 0.0 and driven >= distance_limit:
		want = 0.0
		finished = absf(car.forward_speed) < 0.1
	if _stop < stops.size():
		var stop: Dictionary = stops[_stop]
		var me := fposmod(s + (car.body_size.z * 0.5 if stop.front else 0.0), path.length)
		var to_stop := path.delta_s(float(stop.s), me)
		if to_stop < 12.0:
			want = minf(want, sqrt(maxf(to_stop, 0.0) * 2.0 * 0.9))
			if to_stop < 0.35 or (_held > 0.0):
				want = 0.0
				if absf(car.forward_speed) < 0.1:
					_held += delta
				if _held >= float(stop.hold):
					_stop += 1
					_held = 0.0
					want = cruise
	_drive_to(want)


func _drive_to(want: float) -> void:
	var speed := car.forward_speed
	if want <= 0.0:
		car.input.throttle = 0.0
		car.input.brake = clampf(0.4 + speed * 0.4, 0.4, 1.0) if speed > 0.05 or _held > 0.0 or finished else 0.6
		return
	car.input.brake = 0.0 if speed < want + 0.6 else clampf((speed - want) * 0.3, 0.0, 0.5)
	if speed < want:
		car.input.throttle = clampf(0.25 + (want - speed) * 0.25, 0.0, 0.6) if throttle_on_release else 0.0
	else:
		car.input.throttle = 0.0


func _point_at(s: float) -> Vector2:
	var count := path.points.size()
	for i in count:
		var end := path.cumulative[i + 1] if i + 1 < count else path.length
		if s <= end:
			var a := path.points[i]
			var b := path.points[(i + 1) % count]
			var span := maxf(end - path.cumulative[i], 0.0001)
			return a.lerp(b, (s - path.cumulative[i]) / span)
	return path.points[0]
