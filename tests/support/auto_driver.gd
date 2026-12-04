extends RefCounted
## سائق آلي للاختبارات: يقود سيارة اللاعب الحقيقية (فيزياء ومقود ودواسات) على سلسلة مسارات.
## يُستعمل لإثبات أن القيادة السليمة لا تُحتسب عليها مخالفة، ولصنع مخالفات محددة عمداً.

const BRAKE_PLAN := 2.0
const MAX_BRAKE := 0.4
const LINE_GAP := 1.0

var car: PlayerCar
var route: Array[LaneSegment] = []
var index := 0
## نسبة من حد السرعة المكتوب.
var cruise_factor := 0.85
var turn_speed := 4.5
var obeys_lights := true
var stops_at_minor := true
var signals := true
## يُنادى مرة قبل كل انعطاف: نظرة المرآة.
var on_mirror := Callable()
## صحيح: يخرج إلى يمين المسار بهذه الإزاحة ويقف.
var pulling_over := false
var pull_over_offset := 2.7
var finished := false
## مركبات ومشاة يراهم السائق: دالتان تعيدان [{position, velocity, length}] و Array[Vector2].
var vehicles := Callable()
var walkers := Callable()
## شبكة الطرق: لمعرفة خطوط العبور والوقوف قبلها حين يكون عليها ماشٍ.
var network: RoadNetwork

var _waited := 0.0
var _released: LaneSegment
var _mirror_for: LaneSegment


func _init(player_car: PlayerCar, lanes: Array[LaneSegment]) -> void:
	car = player_car
	route = lanes


## يجهّز السيارة كما يفعل سائق ملتزم: حزام، محرك، D، وتحرير فرامل اليد.
func prepare() -> void:
	car.controls.seatbelt = true
	car.drivetrain.start_engine()
	car.drivetrain.selector = Drivetrain.Selector.DRIVE
	car.controls.handbrake = false


func step(delta: float) -> void:
	var position := Vector2(car.global_position.x, car.global_position.z)
	var speed := car.forward_speed
	var lane := route[index]
	var hit := lane.project(position)
	while index < route.size() - 1 and (hit.x >= lane.length - 0.3 or (_is_sibling(lane, route[index + 1]) and hit.x > 4.0)):
		index += 1
		lane = route[index]
		hit = lane.project(position)
	var s := hit.x
	if index == route.size() - 1 and s >= lane.length - 4.0:
		finished = true

	var target_speed := lane.posted_limit * cruise_factor
	if lane.kind == LaneSegment.Kind.CONNECTOR and lane.turn != LaneSegment.Turn.STRAIGHT:
		target_speed = minf(target_speed, turn_speed)
	# المناطق البطيئة (مطب، سيطرة) على الطريق أمامه: يخفّف لها من بعيد بقدر سرعته، لا من 12 متراً.
	var before := -s
	for hop in 10:
		if index + hop >= route.size() or before > 220.0:
			break
		var upcoming := route[index + hop]
		for zone in upcoming.slow_zones:
			if before + zone.y < 0.0:
				continue
			var to_zone := before + zone.x - car.body_size.z * 0.5 - 2.0
			target_speed = minf(target_speed, _approach_speed(to_zone, zone.z * 0.9) if to_zone > 0.0 else zone.z * 0.9)
		before += upcoming.length
	var following: LaneSegment = route[index + 1] if index < route.size() - 1 else null
	var turning := following != null and following.kind == LaneSegment.Kind.CONNECTOR \
		and following.turn != LaneSegment.Turn.STRAIGHT
	var to_end := lane.length - s
	if turning:
		target_speed = minf(target_speed, _approach_speed(to_end, turn_speed))
	if lane.kind == LaneSegment.Kind.ARM_IN:
		var to_line := lane.stop_s - s - car.body_size.z * 0.5
		if turning and signals and to_line < 30.0:
			car.controls.indicator = CarControls.Indicator.LEFT if following.turn != LaneSegment.Turn.RIGHT else CarControls.Indicator.RIGHT
			if _mirror_for != lane and on_mirror.is_valid():
				_mirror_for = lane
				on_mirror.call()
		if _must_stop(lane) and to_line > -0.5:
			target_speed = minf(target_speed, _approach_speed(to_line - LINE_GAP, 0.0))
			if absf(speed) < 0.2 and to_line < LINE_GAP + 2.0:
				_waited += delta
				if lane.is_minor and _waited > 1.0:
					_released = lane
	elif lane.kind == LaneSegment.Kind.ARM_OUT and not pulling_over:
		car.controls.indicator = CarControls.Indicator.OFF
		_waited = 0.0
		# السائق يرى إشارة التقاطع التالي من بعيد، لا حين يبلغ ذراعه القصير: يبدأ التخفيف من هنا.
		# (بغير ذلك كان يدخل ذراعاً طوله 14 متراً بسرعة 60 والإشارة حمراء، فلا يسعه الوقوف.)
		if following != null and following.kind == LaneSegment.Kind.ARM_IN and _must_stop(following):
			var to_next_line := to_end + following.stop_s - car.body_size.z * 0.5
			target_speed = minf(target_speed, _approach_speed(to_next_line - LINE_GAP, 0.0))
	if finished or pulling_over:
		target_speed = 0.0 if finished else minf(target_speed, maxf(speed - BRAKE_PLAN * 0.5, 0.0))
	if pulling_over:
		car.controls.indicator = CarControls.Indicator.RIGHT

	target_speed = minf(target_speed, _speed_for_traffic(position))

	var ahead := _point_ahead(s + 3.5 + maxf(speed, 0.0) * 0.6)
	var local := car.global_transform.affine_inverse() * Vector3(ahead.x, car.global_position.y, ahead.y)
	car.input.steer = clampf(atan2(local.x, local.z) / car.max_steer, -1.0, 1.0)
	var error := target_speed - speed
	car.input.throttle = clampf(error * 0.5, 0.0, 0.7) if error > 0.0 else 0.0
	car.input.brake = clampf(-error * 0.3, 0.0, MAX_BRAKE) if error < -0.3 else 0.0
	if target_speed <= 0.05 and absf(speed) < 0.6:
		car.input.brake = MAX_BRAKE
		car.input.throttle = 0.0


## يحافظ على مسافة ممن أمامه على مساره، ويقف للماشي على الطريق.
func _speed_for_traffic(position: Vector2) -> float:
	var limit := INF
	var forward := Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
	var probes: Array[Vector2] = []
	for step_ahead in 32:
		probes.append(_point_ahead(route[index].project(position).x + step_ahead))
	if vehicles.is_valid():
		for other: Dictionary in vehicles.call():
			var gap := _gap_on_path(probes, other.position, 2.0)
			if gap < INF:
				gap -= car.body_size.z * 0.5 + float(other.get("length", 4.4)) * 0.5
				var their_speed := maxf((other.velocity as Vector2).dot(forward), 0.0)
				# فجوة ثانيتين زائد مترين.
				limit = minf(limit, _approach_speed(gap - 2.5 - their_speed * 2.0, their_speed))
				continue
			# مركبة تعبر مساره في التقاطع (يمينه أو يساره، أو مقابلة وهو ينعطف): ينظر أين تكون بعد ثانية
			# وثانيتين، ويعطيها الطريق إن كانت ستقف على مساره قريباً منه. كان يدخل في عرضها.
			var velocity: Vector2 = other.get("velocity", Vector2.ZERO)
			if velocity.length() < 0.5:
				continue
			for seconds: float in [0.5, 1.0, 1.5, 2.0]:
				var later := _gap_on_path(probes, (other.position as Vector2) + velocity * seconds, 2.2)
				if later < INF and later < maxf(car.forward_speed, 2.0) * seconds + 8.0:
					limit = minf(limit, _approach_speed(later - car.body_size.z * 0.5 - 3.0, 0.0))
					break
	if walkers.is_valid():
		var on_road: Array = walkers.call()
		for walker: Vector2 in on_road:
			var gap := _gap_on_path(probes, walker, 2.5)
			if gap < INF:
				limit = minf(limit, _approach_speed(gap - car.body_size.z * 0.5 - 4.5, 0.0))
		limit = minf(limit, _speed_for_crossings(probes, on_road))
	return limit


## يقف قبل خط العبور ما دام عليه ماشٍ، كما يفعل السائق الملتزم. من دخل المنطقة قبل الماشي يكمل.
func _speed_for_crossings(probes: Array[Vector2], on_road: Array) -> float:
	if network == null:
		return INF
	var limit := INF
	var zone := 1.6 + car.body_size.z * 0.5 + 0.6
	for crossing: Dictionary in network.crossings:
		var occupied := false
		for walker: Vector2 in on_road:
			var offset: Vector2 = walker - (crossing.center as Vector2)
			if absf(offset.dot(crossing.outward)) < 2.5 and absf(offset.dot(crossing.across)) < float(crossing.half) + 1.0:
				occupied = true
		if not occupied:
			continue
		for i in probes.size():
			var offset: Vector2 = probes[i] - (crossing.center as Vector2)
			if absf(offset.dot(crossing.outward)) < zone and absf(offset.dot(crossing.across)) < float(crossing.half):
				if i > 0:
					limit = minf(limit, _approach_speed(float(i) - 1.5, 0.0))
				break
	return limit


func _gap_on_path(probes: Array[Vector2], point: Vector2, corridor: float) -> float:
	for i in range(1, probes.size()):
		if probes[i].distance_to(point) < corridor:
			return probes[0].distance_to(point)
	return INF


func _must_stop(lane: LaneSegment) -> bool:
	var junction := lane.junction
	if obeys_lights and junction != null and junction.lights != null:
		return junction.lights.state_for(lane.arm) != SignalController.State.GREEN
	return stops_at_minor and lane.is_minor and _released != lane


## أقصى سرعة الآن حتى نبلغ سرعة target بعد مسافة distance بفرملة هادئة.
func _approach_speed(distance: float, target: float) -> float:
	return sqrt(target * target + 2.0 * BRAKE_PLAN * maxf(distance, 0.0))


func _is_sibling(a: LaneSegment, b: LaneSegment) -> bool:
	return a.kind == b.kind and a.kind != LaneSegment.Kind.CONNECTOR and a.cell == b.cell and a.arm == b.arm


## نقطة على المسار بعد s متراً من بداية المقطع الحالي، تمتد إلى المقاطع التالية.
func _point_ahead(s: float) -> Vector2:
	var at := index
	var lane := route[at]
	while s > lane.length and at < route.size() - 1 and not _is_sibling(lane, route[at + 1]):
		s -= lane.length
		at += 1
		lane = route[at]
	var point := lane.position_at(minf(s, lane.length))
	var along := lane.direction_at(minf(s, lane.length))
	if s > lane.length:
		point += along * (s - lane.length)
	if pulling_over:
		point += RoadNetwork.right_of(along) * pull_over_offset
	return point


## يبني سلسلة مسارات من مسار داخل وقائمة الأذرع التي يخرج منها عند كل تقاطع.
static func plan(network: RoadNetwork, start: LaneSegment, out_arms: Array) -> Array[LaneSegment]:
	# المرور الأول: القطع التي نعبرها وذراع الدخول إلى كل منها.
	var steps: Array = []
	var cell := start.cell
	var in_arm := start.arm
	for out_arm: String in out_arms:
		steps.append({"cell": cell, "in": in_arm, "out": out_arm})
		var offset: Vector2 = RoadNetwork.DIRS[out_arm]
		for arm: String in RoadNetwork.DIRS:
			if (RoadNetwork.DIRS[arm] as Vector2).is_equal_approx(-offset):
				in_arm = arm
		cell = _neighbour(network, cell, out_arm)
	# المرور الثاني من الخلف: نختار عند كل تقاطع الوصلة التي تضعنا في المسار المطلوب للتقاطع التالي.
	var wanted := -1
	for i in range(steps.size() - 1, -1, -1):
		var step: Dictionary = steps[i]
		var chosen: LaneSegment
		for connector: LaneSegment in (network.tiles[step.cell].junction as RoadJunction).connectors:
			if connector.arm == step.in and connector.next[0].arm == step.out:
				if chosen == null or connector.next[0].lane_index == wanted:
					chosen = connector
		step["connector"] = chosen
		wanted = chosen.lane_index
	var lanes: Array[LaneSegment] = []
	var current := start
	for step: Dictionary in steps:
		var connector: LaneSegment = step.connector
		var in_lane: LaneSegment = connector.previous
		if current != in_lane:
			lanes.append(current)
		lanes.append(in_lane)
		lanes.append(connector)
		current = connector.next[0]
		lanes.append(current)
		if not current.next.is_empty():
			current = current.next[0]
	return lanes


static func _neighbour(network: RoadNetwork, cell: Vector2i, arm: String) -> Vector2i:
	var here := network.cell_center(cell)
	return network.cell_at(here + (RoadNetwork.DIRS[arm] as Vector2) * network.tile_size)
