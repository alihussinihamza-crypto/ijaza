class_name PedestrianSim
extends RefCounted
## المشاة: يمشون على الرصيف قرب خطوط العبور ويعبرون الشارع.
## عند خط العبور يخرجون حين تستطيع المركبات القادمة التوقف. وفي الشوارع الهادئة يعبر بعضهم
## من غير خط العبور، لكن فقط حين يكون الطريق خالياً لمسافة طويلة.

signal endangered(walker: Walker)
## سيارة اللاعب صدمت ماشياً. speed بالمتر/ثانية، push اتجاه الصدمة.
signal struck(walker: Walker, speed: float, push: Vector2)

const SIDEWALK := "sidewalk"
const ZEBRA := "zebra"
const JAYWALK := "jaywalk"
const ZEBRA_MARGIN := 4.0
const JAYWALK_MARGIN := 28.0
const PLAYER_BRAKE := 3.0
const PLAYER_MARGIN := 6.0
const PLAYER_JAYWALK_DISTANCE := 32.0
const DANGER_DISTANCE := 2.7
const DANGER_SPEED := 1.2
const FREEZE_S := 1.5
const MAX_REACH := 12.0
## الماشي يقف قبل سيارة واقفة: ينظر هذه المسافة أمامه، ولا يقترب من مركزها أكثر من هذا.
const CAR_LOOKAHEAD := 1.0
const CAR_KEEP_OUT := 2.0
## جسم المركبة يُوسَّع بهذا المقدار حول الماشي: لا يلامسها ولا يمرّ خلالها.
const BODY_MARGIN := 0.45
## سيارة اللاعب تصدم الماشي إن بلغه جسمها وهي أسرع من هذا (متر/ثانية). دون ذلك يتنحّى عنها.
## فوق سرعة زحف الأوتوماتيك (نحو 1.6): من حرّر الفرامل وزحف لا يُسقط أحداً، بل يتنحّى عنه الماشي.
const STRIKE_SPEED := 2.0
const STRIKE_MARGIN := 0.3
## موضع من سقط أمام مقدمة السيارة وهي ما زالت تتحرك (بالمتر من المقدمة؛ سالب لأن العرض يزيحه إلى الأمام).
const CARRY_AHEAD := -0.25
## أقصى ما تدفعه المقدمة أمامها قبل أن يُزاح إلى جنب السيارة: لا يُجرّ على الطريق.
const CARRY_MAX_M := 2.5
## سرعة تنحّي الماشي عن سيارة تزحف نحوه (متر/ثانية).
const STEP_ASIDE_SPEED := 1.6


var network: RoadNetwork


class Walker:
	extends RefCounted
	var points: Array[Vector2] = []
	## نوع المسير من النقطة i إلى التي بعدها.
	var legs: Array[String] = []
	var crossing: Dictionary = {}
	## ذهاب وإياب على المسار نفسه، أو دوران في حلقة.
	var ping_pong := true
	var step_direction := 1
	var index := 0
	var position := Vector2.ZERO
	var heading := Vector2(0, 1)
	var speed := 1.3
	var waiting := false
	var on_road := false
	var frozen := 0.0
	var color := Color.WHITE
	## سقط بعد أن صدمته سيارة اللاعب: لا يتحرك حتى يُنقل.
	var down := false
	## الجهة التي يدور منها حول مركبة في طريقه (+1 أو -1)، وصفر حين لا عائق.
	var detour := 0.0
	## نُقل من المشهد (الإسعاف أخذه): لا يُحسب ولا يُرسم.
	var gone := false
	## اتجاه سقوطه (اتجاه الصدمة).
	var fell_toward := Vector2.ZERO
	## كم دفعته مقدمة السيارة بعد سقوطه (بالمتر).
	var carried := 0.0
	var _warned := false

	func target_index() -> int:
		if ping_pong:
			return index + step_direction
		return (index + 1) % points.size()

	func current_leg() -> String:
		if ping_pong:
			return legs[mini(index, index + step_direction)]
		return legs[index]


var walkers: Array[Walker] = []
var traffic: TrafficSim
## أجسام المركبات حول المشاة الآن، تزوّدها الخريطة كل خطوة:
## {position, heading, half: Vector2(نصف العرض، نصف الطول), speed, player}. المرور وسيارة اللاعب والواقفات.
var bodies: Array[Dictionary] = []

var _rng := RandomNumberGenerator.new()


func setup(road_network: RoadNetwork, traffic_sim: TrafficSim, count: int, random_seed: int = 1) -> void:
	network = road_network
	traffic = traffic_sim
	_rng.seed = random_seed
	if network.crossings.is_empty():
		return
	var palette := ["c9ccd1", "5d87b5", "7b2d26", "2e7d4f", "e8dcc0", "23262b", "b08d57"]
	for i in count:
		var crossing: Dictionary = network.crossings[i % network.crossings.size()]
		var walker := Walker.new()
		walker.crossing = crossing
		# في الشوارع الهادئة نصف المشاة يعبرون أيضاً من غير خط العبور.
		var loops: bool = crossing.quiet_street and (i / network.crossings.size()) % 2 == 1
		_build_path(walker, crossing, loops)
		walker.index = _rng.randi_range(0, walker.points.size() - 2)
		walker.position = walker.points[walker.index]
		walker.speed = _rng.randf_range(1.1, 1.5)
		walker.color = Color(palette[_rng.randi() % palette.size()])
		walkers.append(walker)


func step(delta: float) -> void:
	var on_road: Array[Vector2] = []
	for walker in walkers:
		if walker.gone:
			continue
		_update(walker, delta)
		if walker.on_road:
			on_road.append(walker.position)
	if traffic != null:
		traffic.pedestrians_on_road = on_road


func _build_path(walker: Walker, crossing: Dictionary, loops: bool) -> void:
	var across: Vector2 = crossing.across
	var outward: Vector2 = crossing.outward
	var kerb: float = float(crossing.half) + float(crossing.sidewalk) * 0.5
	var reach := minf(crossing.reach, MAX_REACH)
	var near_a: Vector2 = crossing.center + across * kerb
	var near_b: Vector2 = crossing.center - across * kerb
	var far_a := near_a + outward * reach
	var far_b := near_b + outward * reach
	walker.ping_pong = not loops
	if loops:
		walker.points = [near_a, far_a, far_b, near_b]
		walker.legs = [SIDEWALK, JAYWALK, SIDEWALK, ZEBRA]
	else:
		walker.points = [far_a, near_a, near_b, far_b]
		walker.legs = [SIDEWALK, ZEBRA, SIDEWALK]


func _update(walker: Walker, delta: float) -> void:
	if walker.down:
		_carried_by_player(walker)
		return
	if _struck_by_player(walker):
		return
	if _steps_aside(walker, delta):
		return
	if walker.frozen > 0.0:
		walker.frozen -= delta
		return
	var leg := walker.current_leg()
	var target := walker.points[walker.target_index()]
	var crossing_now := leg != SIDEWALK
	if crossing_now and walker.position.distance_to(walker.points[walker.index]) < 0.05:
		# عند الحافة: يتأكد قبل النزول إلى الشارع.
		walker.waiting = not _may_cross(walker, leg)
		if walker.waiting:
			walker.on_road = false
			return
	var to_target := target - walker.position
	var distance := to_target.length()
	var travel := walker.speed * delta
	if distance > 0.001:
		walker.heading = to_target / distance
	var step_to := target if travel >= distance else walker.position + walker.heading * travel
	if _inside_a_body(step_to + walker.heading * 0.35) or _blocked_by_car(walker):
		# مركبة في طريقه: لا يمشي خلالها. يدور حول طرفها إن وجد منفذاً، وإلا انتظر.
		var around := _way_around(walker, travel)
		walker.waiting = around == Vector2.ZERO
		if not walker.waiting:
			walker.position += around
			walker.on_road = crossing_now and _between_kerbs(walker)
		return
	walker.waiting = false
	walker.detour = 0.0
	if travel >= distance:
		walker.position = target
		_arrive(walker)
	else:
		walker.position += walker.heading * travel
	walker.on_road = crossing_now and _between_kerbs(walker)
	if walker.on_road:
		_check_danger(walker)
	else:
		walker._warned = false


## هل النقطة داخل جسم مركبة (موسَّعاً بهامش الماشي)؟
func _inside_a_body(point: Vector2, margin: float = BODY_MARGIN) -> bool:
	for body: Dictionary in bodies:
		if _inside(body, point, margin):
			return true
	return false


static func _inside(body: Dictionary, point: Vector2, margin: float) -> bool:
	var offset: Vector2 = point - (body.position as Vector2)
	var heading: Vector2 = body.heading
	var half: Vector2 = body.half
	return absf(offset.dot(heading)) < half.y + margin and absf(offset.dot(Vector2(-heading.y, heading.x))) < half.x + margin


## يدور بالماشي حول المركبة التي أمامه: ينزلق على حافة جسمها نحو الطرف الذي يقرّبه من وجهته،
## ويثبت على جهته حتى يتجاوزها (بغير ذلك يتردد بين الجهتين ويبقى مكانه). صفر إن انسدّ الطريق.
func _way_around(walker: Walker, travel: float) -> Vector2:
	var probe := walker.position + walker.heading * (travel + 0.35)
	var blocker: Dictionary = {}
	for body: Dictionary in bodies:
		if _inside(body, probe, BODY_MARGIN):
			blocker = body
			break
	if blocker.is_empty():
		return Vector2.ZERO
	var along: Vector2 = blocker.heading
	var across := Vector2(-along.y, along.x)
	var half: Vector2 = blocker.half
	var offset: Vector2 = walker.position - (blocker.position as Vector2)
	# على أي وجه من الجسم يقف؟ الوجه الجانبي يُنزلق عليه طولاً، والأمامي أو الخلفي عرضاً.
	var beside := absf(offset.dot(across)) - half.x > absf(offset.dot(along)) - half.y
	var tangent := along if beside else across
	if walker.detour == 0.0:
		var pull := walker.heading.dot(tangent)
		# وجهته تميل إلى طرف: يذهب إليه. وإن واجه الجسم مباشرة فإلى الطرف الأقرب منه.
		walker.detour = signf(pull) if absf(pull) > 0.25 else (signf(offset.dot(tangent)) if absf(offset.dot(tangent)) > 0.05 else 1.0)
	var step := tangent * walker.detour * travel
	if _inside_a_body(walker.position + step):
		return Vector2.ZERO
	return step


## سيارة اللاعب بلغت الماشي وهي تتحرك: يسقط. الماشي على الرصيف يُصدم أيضاً إن صعدت السيارة إليه.
func _struck_by_player(walker: Walker) -> bool:
	for body: Dictionary in bodies:
		if not bool(body.get("player", false)) or float(body.get("speed", 0.0)) < STRIKE_SPEED:
			continue
		if _inside(body, walker.position, STRIKE_MARGIN):
			walker.down = true
			walker.waiting = true
			var velocity: Vector2 = body.get("velocity", body.heading)
			walker.fell_toward = velocity.normalized() if velocity.length() > 0.1 else (body.heading as Vector2)
			# يبقى على الطريق في حساب المرور: المركبات تقف دونه.
			walker.on_road = true
			struck.emit(walker, float(body.speed), walker.fell_toward)
			return true
	return false


## من سقط لا تمرّ السيارة من فوقه، أماماً ولا رجوعاً: طرفها يدفعه قليلاً وهي ما زالت تتحرك (فيبقى ظاهراً
## أمامها لا تحتها)، ثم يُزاح إلى جنبها. لا يُجرّ على الطريق مهما واصل السائق.
## (العرض يرسمه مستلقياً من قدميه في اتجاه سقوطه، وقدماه بعد موضعه بقليل.)
func _carried_by_player(walker: Walker) -> void:
	for body: Dictionary in bodies:
		if not bool(body.get("player", false)):
			continue
		var heading: Vector2 = body.heading
		var side := Vector2(-heading.y, heading.x)
		var velocity: Vector2 = body.get("velocity", Vector2.ZERO)
		var half: Vector2 = body.half
		var offset: Vector2 = walker.position - (body.position as Vector2)
		var along := offset.dot(heading)
		var across := offset.dot(side)
		var reach := half.y + CARRY_AHEAD
		if absf(across) >= half.x + STRIKE_MARGIN or absf(along) >= reach:
			continue
		var travel := velocity.dot(heading)
		if absf(travel) > 0.05 and walker.carried < CARRY_MAX_M:
			var way := signf(travel)
			walker.carried += absf(way * reach - along)
			walker.position += heading * (way * reach - along)
			walker.fell_toward = heading * way
		else:
			var out := 1.0 if across >= 0.0 else -1.0
			walker.position += side * (out * (half.x + STRIKE_MARGIN + 0.25) - across)


## سيارة اللاعب تزحف نحوه ببطء (أقل من سرعة الصدم) وبلغه جسمها: يتنحّى إلى أقرب جنبيها، ولا تمرّ من خلاله.
func _steps_aside(walker: Walker, delta: float) -> bool:
	for body: Dictionary in bodies:
		if not bool(body.get("player", false)) or not _inside(body, walker.position, STRIKE_MARGIN):
			continue
		var heading: Vector2 = body.heading
		var side := Vector2(-heading.y, heading.x)
		var half: Vector2 = body.half
		var offset: Vector2 = walker.position - (body.position as Vector2)
		var along := offset.dot(heading)
		var across := offset.dot(side)
		var out := 1.0 if across >= 0.0 else -1.0
		# يخرج من أمام السيارة (أو خلفها) أولاً، ويمشي إلى جنبها.
		var ends := half.y + STRIKE_MARGIN + 0.02
		if absf(along) > half.y - 0.2:
			walker.position += heading * (signf(along) * ends - along)
		walker.position += side * out * minf(STEP_ASIDE_SPEED * delta, half.x + STRIKE_MARGIN + 0.05 - absf(across))
		walker.heading = side * out
		walker.waiting = false
		return true
	return false


## بداية قيادة جديدة: من سقط أو نُقل يعود ماشياً.
func revive_all() -> void:
	for walker in walkers:
		walker.down = false
		walker.gone = false
		walker.carried = 0.0
		walker.waiting = false
		walker.frozen = 0.0


func _blocked_by_car(walker: Walker) -> bool:
	if traffic == null:
		return false
	var ahead := walker.position + walker.heading * CAR_LOOKAHEAD
	for obstacle in traffic.obstacles:
		var velocity: Vector2 = obstacle.get("velocity", Vector2.ZERO)
		if velocity.length() < DANGER_SPEED and ahead.distance_to(obstacle.position) < CAR_KEEP_OUT \
				and walker.position.distance_to(obstacle.position) > ahead.distance_to(obstacle.position):
			return true
	return false


func _arrive(walker: Walker) -> void:
	if walker.ping_pong:
		walker.index += walker.step_direction
		if walker.index == 0 or walker.index == walker.points.size() - 1:
			walker.step_direction = -walker.step_direction
	else:
		walker.index = (walker.index + 1) % walker.points.size()


func _between_kerbs(walker: Walker) -> bool:
	var crossing := walker.crossing
	var offset: float = (walker.position - (crossing.center as Vector2)).dot(crossing.across)
	return absf(offset) < float(crossing.half)


func _may_cross(walker: Walker, leg: String) -> bool:
	var crossing := walker.crossing
	var half: float = crossing.half
	var middle := (walker.points[walker.index] + walker.points[walker.target_index()]) * 0.5
	var zebra := leg == ZEBRA
	if zebra and not _signal_lets_walk(crossing):
		return false
	if traffic != null:
		if not traffic.can_cross(middle, half, ZEBRA_MARGIN if zebra else JAYWALK_MARGIN):
			return false
		for obstacle in traffic.obstacles:
			var offset: Vector2 = middle - (obstacle.position as Vector2)
			var distance := offset.length()
			var velocity: Vector2 = obstacle.get("velocity", Vector2.ZERO)
			var speed := velocity.length()
			if distance < half + 3.0:
				return false
			if not zebra and distance < PLAYER_JAYWALK_DISTANCE:
				return false
			var approaching := velocity.dot(offset) > 0.0
			if approaching and distance < speed * speed / (2.0 * PLAYER_BRAKE) + PLAYER_MARGIN + half:
				return false
	return true


## عند خط عبور بإشارة ضوئية ينتظر الماشي حتى تحمرّ إشارة الشارع الذي يقطعه.
## بغير ذلك كان يخرج أمام سائق إشارته خضراء، فيُحاسَب السائق على أسبقية مشاة لم يخطئ فيها.
func _signal_lets_walk(crossing: Dictionary) -> bool:
	if network == null or not crossing.has("cell"):
		return true
	var tile: Dictionary = network.tiles.get(crossing.cell, {})
	var junction: RoadJunction = tile.get("junction")
	if junction == null or junction.lights == null:
		return true
	return junction.lights.state_for(str(crossing.arm)) == SignalController.State.RED


## سيارة اللاعب تمر قريباً جداً من ماشٍ على الطريق.
func _check_danger(walker: Walker) -> void:
	if traffic == null or walker._warned:
		return
	for obstacle in traffic.obstacles:
		var velocity: Vector2 = obstacle.get("velocity", Vector2.ZERO)
		if (obstacle.position as Vector2).distance_to(walker.position) < DANGER_DISTANCE and velocity.length() > DANGER_SPEED:
			walker._warned = true
			walker.frozen = FREEZE_S
			endangered.emit(walker)
			return
