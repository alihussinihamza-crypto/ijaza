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
## المشاة بينهم (القرار 190): مسافة بين مركزي شخصين لا يقترب أحدهما دونها من الآخر (كتفان بعرض نحو نصف متر).
const PERSON_GAP := 0.62
## بُعد مركز الماشي عن جدار أو عمود أو شاخصة أو شجرة أو حاوية: نصف جسمه وذراعه.
const THING_MARGIN := 0.32
## يمشي على يمين خط مسيره بهذا القدر، فيتقابل الذاهب والآتي دون أن يصطدما.
const KEEP_RIGHT := 0.35
## ما يتركه بينه وبين حافة الرصيف أو السور حين يحيد إلى جنب.
const SIDE_ROOM := 0.42
## عرض ممر العبور المتاح للحيدان (خطوط العبور بطول 3 أمتار).
const CROSSING_ROOM := 1.0
## كم يتحرك جانبياً في الثانية حين يغيّر موضعه على الرصيف، وكل كم يعيد النظر أمامه.
const LANE_SPEED := 0.9
const REPLAN_S := 0.15
## كم ينظر أمامه بحثاً عن أناس وعوائق، والنقطة التي يقصدها أمامه على خط مسيره.
const LOOK_AHEAD := 2.6
const AIM_AHEAD := 1.2
## تسارع المشي وتباطؤه (متر/ثانية²): لا يبدأ ولا يقف دفعة واحدة.
const ACCEL := 2.5
const DECEL := 5.0
## أقصى سرعة يدور بها جسمه (راديان/ثانية).
const TURN_RATE := 5.0
## محجوز بأناس أمامه أكثر من هذا: يتنحّى إلى أقصى يمينه مدة YIELD_S ليفسح الطريق.
const BLOCKED_YIELD_S := 0.6
const YIELD_S := 2.0
## من احتُجز قرب آخر مقطعه يُعدّ بلغه (لا ينتظر أن يخلو موضع يقف فيه غيره).
const ARRIVE_NEAR := 1.0
## رجل المرور والمسعف: الماشي لا يقترب منهما دون هذا، ويتنحّى إن اقتربا منه.
const STAFF_GAP := 0.75
const PEOPLE_CELL := 2.0
## سرعة ابتعاد من صار ملاصقاً لغيره.
const SEPARATE_SPEED := 0.6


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
	## إزاحته الجانبية عن خط مسيره (موجبة إلى يمينه) وما يقصده منها: على يمين الرصيف، ويحيد عن العوائق والناس.
	var lane := 0.0
	var lane_goal := 0.0
	## الاتجاه الذي يواجهه جسمه: يدور نحو اتجاه المشي بسرعة محدودة، فلا يلتفت دفعة واحدة.
	var facing := Vector2(0, 1)
	## سرعته الفعلية على الأرض (متر/ثانية): بها تُضبط حركة المشي في العرض فلا تنزلق القدمان.
	var pace := 0.0
	## السرعة التي يمشي بها الآن (تتسارع وتتباطأ نحو speed أو نحو سرعة من أمامه).
	var moving := 0.0
	## نزل من الرصيف في مقطع العبور هذا: فحص الطريق مرة واحدة عند الحافة.
	var started := false
	## كم بقي محجوزاً بأناس في طريقه، وكم بقي من تنحّيه إلى أقصى يمينه.
	var blocked_s := 0.0
	var yield_s := 0.0
	var _replan := 0.0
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
## ما لا يتحرك في طريق المشاة (جدران، أعمدة، شواخص، شجر، حاويات)، تزوّده الخريطة قبل setup.
var obstacles := WalkObstacles.new()

## رجل المرور والمسعف حين يمشيان في الشارع: يتنحّى المشاة عنهما. تزوّدها الخريطة كل خطوة.
var staff: Array[Vector2] = []

## إن حُدِّد (المشهد خلف القائمة): المشاة على أقرب خطوط العبور إليه أولاً، فيُرون من مدار الكاميرا.
var focus := Vector2.INF

var _rng := RandomNumberGenerator.new()
## المشاة في مربعات بطول PEOPLE_CELL، تُبنى كل خطوة: السؤال عمّن حول ماشٍ لا يمرّ بالجميع.
var _people: Dictionary = {}
## مصفوفة _nearby المعادة.
var _nearby_found: Array = []


func setup(road_network: RoadNetwork, traffic_sim: TrafficSim, count: int, random_seed: int = 1) -> void:
	network = road_network
	traffic = traffic_sim
	_rng.seed = random_seed
	if network.crossings.is_empty():
		return
	var palette := ["c9ccd1", "5d87b5", "7b2d26", "2e7d4f", "e8dcc0", "23262b", "b08d57"]
	# خطوط العبور بأوزانها (crowd): خط في السوق يأخذ ثلاثة مشاة حيث يأخذ غيره واحداً.
	# كل عنصر [خط العبور، رقم النسخة]: نسخ الخط الواحد تتناوب بين العبور من الخط ومن غيره.
	var pool: Array = []
	var ordered: Array = network.crossings.duplicate()
	if focus != Vector2.INF:
		ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return (a.center as Vector2).distance_squared_to(focus) < (b.center as Vector2).distance_squared_to(focus))
	for crossing: Dictionary in ordered:
		for copy in int(crossing.get("crowd", 1)):
			pool.append([crossing, copy])
	for i in count:
		var slot := pool_slot(i, count, pool.size(), focus != Vector2.INF)
		var crossing: Dictionary = pool[slot][0]
		var walker := Walker.new()
		walker.crossing = crossing
		# في الشوارع الهادئة نصف المشاة يعبرون أيضاً من غير خط العبور.
		var loops: bool = crossing.quiet_street and (i / pool.size() + int(pool[slot][1]) + (i if count < pool.size() else 0)) % 2 == 1
		_build_path(walker, crossing, loops)
		walker.speed = _rng.randf_range(1.1, 1.5)
		_place(walker)
		walker.color = Color(palette[_rng.randi() % palette.size()])
		walkers.append(walker)


## خانة الماشي i من count في توزيع حجمه size (خطوط العبور بأوزانها، مرتبة من الشمال إلى الجنوب أو من الأقرب
## إلى focus). إن قلّ المشاة عن الخانات توزّعوا على التوزيع كله (كان الأوائل وحدهم يأخذونها، فخلا نصف المدينة
## الجنوبي على «منخفضة»)، إلا قرب focus حيث يأخذون الأقرب. وإن كثروا دار التوزيع عليهم كما كان.
static func pool_slot(i: int, count: int, size: int, nearest_first := false) -> int:
	if count >= size or nearest_first:
		return i % size
	return (i * size) / count


## موضع البداية: على رصيف من مسيره، بعيداً عن غيره من المشاة وعن العوائق (كان اثنان يبدآن في نقطة واحدة).
func _place(walker: Walker) -> void:
	var sidewalks: Array[int] = []
	for leg in walker.legs.size():
		if walker.legs[leg] == SIDEWALK:
			sidewalks.append(leg)
	var best := {}
	var lane := clampf(KEEP_RIGHT, -_room(walker, SIDEWALK), _room(walker, SIDEWALK))
	for attempt in 12:
		var leg: int = sidewalks[_rng.randi() % sidewalks.size()]
		var forward := not walker.ping_pong or _rng.randf() < 0.5
		var index := leg if forward else leg + 1
		var start := walker.points[index]
		var end := walker.points[leg + 1 if forward else leg]
		var length := start.distance_to(end)
		var direction := (end - start) / maxf(length, 0.001)
		# ثلاثة أمتار على الأقل أمامه قبل آخر المقطع.
		var along := _rng.randf_range(0.3, maxf(length - 3.0, 0.3))
		var point := start + direction * along + RoadNetwork.right_of(direction) * lane
		var room := INF
		for other in walkers:
			room = minf(room, other.position.distance_to(point))
		if obstacles.blocks(point, THING_MARGIN):
			room = -1.0
		if best.is_empty() or room > float(best.room):
			best = {"room": room, "index": index, "direction": 1 if forward else -1, "point": point, "heading": direction}
		if room > 2.0:
			break
	walker.index = best.index
	walker.step_direction = best.direction
	walker.position = best.point
	walker.heading = best.heading
	walker.facing = best.heading
	walker.lane = lane
	walker.lane_goal = lane


func step(delta: float) -> void:
	_index_people()
	var on_road: Array[Vector2] = []
	for walker in walkers:
		if walker.gone:
			continue
		var before := walker.position
		_update(walker, delta)
		_separate(walker, delta)
		_settle(walker, before, delta)
		if walker.on_road:
			on_road.append(walker.position)
	if traffic != null:
		traffic.pedestrians_on_road = on_road


## بعد الخطوة: سرعته الفعلية على الأرض (لحركة المشي)، وجسمه يدور نحو اتجاه مشيه بسرعة محدودة.
func _settle(walker: Walker, before: Vector2, delta: float) -> void:
	if delta <= 0.0:
		return
	var moved := walker.position.distance_to(before)
	walker.pace = 0.0 if walker.down else moved / delta
	if walker.down:
		return
	var toward := walker.heading
	if moved > 0.0005:
		toward = (walker.position - before) / moved
	elif not walker.waiting and walker.moving < 0.05:
		toward = walker.facing
	var angle := walker.facing.angle_to(toward)
	walker.facing = walker.facing.rotated(clampf(angle, -TURN_RATE * delta, TURN_RATE * delta)).normalized()


## من صار أقرب من PERSON_GAP إلى غيره (دفعته سيارة تزحف، أو تنحّى عن رجل المرور) يبتعد عنه بهدوء.
func _separate(walker: Walker, delta: float) -> void:
	if walker.down:
		return
	var push := Vector2.ZERO
	for other: Walker in _nearby(walker.position, PERSON_GAP):
		if other == walker or other.gone:
			continue
		var offset := walker.position - other.position
		var distance := offset.length()
		if distance >= PERSON_GAP:
			continue
		var away := offset / distance if distance > 0.001 else RoadNetwork.right_of(walker.heading)
		push += away * minf(SEPARATE_SPEED * delta, (PERSON_GAP - distance) * (1.0 if other.down else 0.5))
	if push != Vector2.ZERO and not obstacles.blocks(walker.position + push, THING_MARGIN) \
			and not _inside_a_body(walker.position + push, 0.0):
		walker.position += push


func _index_people() -> void:
	_people.clear()
	for walker in walkers:
		if walker.gone:
			continue
		var key := Vector2i(floori(walker.position.x / PEOPLE_CELL), floori(walker.position.y / PEOPLE_CELL))
		if not _people.has(key):
			_people[key] = []
		(_people[key] as Array).append(walker)


## المشاة حول نقطة ضمن reach (تقريباً: كل من في المربعات التي يبلغها).
## المصفوفة نفسها تُعاد في كل نداء (كانت تُنشأ مئات المرات في كل خطوة):
## لا يُنادى _nearby وما زالت نتيجة نداء سابق قيد المرور عليها.
func _nearby(point: Vector2, reach: float) -> Array:
	var found := _nearby_found
	found.clear()
	var low := Vector2i(floori((point.x - reach) / PEOPLE_CELL), floori((point.y - reach) / PEOPLE_CELL))
	var high := Vector2i(floori((point.x + reach) / PEOPLE_CELL), floori((point.y + reach) / PEOPLE_CELL))
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var key := Vector2i(x, y)
			if _people.has(key):
				found.append_array(_people[key])
	return found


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
	if _makes_way_for_staff(walker, delta):
		return
	if walker.frozen > 0.0:
		walker.frozen -= delta
		walker.moving = 0.0
		return
	var leg := walker.current_leg()
	var crossing_now := leg != SIDEWALK
	if crossing_now and not walker.started:
		# عند الحافة: يتأكد قبل النزول إلى الشارع.
		walker.waiting = not _may_cross(walker, leg)
		if walker.waiting:
			walker.on_road = false
			walker.moving = 0.0
			return
		walker.started = true
	var start := walker.points[walker.index]
	var end := walker.points[walker.target_index()]
	var length := start.distance_to(end)
	if length < 0.01:
		_arrive(walker)
		return
	var along_dir := (end - start) / length
	var side := RoadNetwork.right_of(along_dir)
	var along := (walker.position - start).dot(along_dir)
	if along >= length - 0.02:
		_arrive(walker)
		return
	walker._replan -= delta
	if walker.yield_s > 0.0:
		walker.yield_s -= delta
	if walker._replan <= 0.0:
		walker._replan = REPLAN_S
		walker.lane_goal = _choose_lane(walker, start, along_dir, side, along, length, _room(walker, leg))
	walker.lane = move_toward(walker.lane, walker.lane_goal, LANE_SPEED * delta)
	var aim := start + along_dir * minf(along + AIM_AHEAD, length) + side * walker.lane
	if aim.distance_to(walker.position) > 0.001:
		walker.heading = (aim - walker.position).normalized()
	# يتباطأ وهو يستدير، ويتبع من أمامه بسرعته بدل أن يدخل فيه.
	var turning := clampf(0.3 + 0.7 * walker.facing.dot(walker.heading), 0.3, 1.0)
	var wanted := minf(walker.speed * turning, _room_ahead(walker, start, along_dir, side, along))
	walker.moving = move_toward(walker.moving, wanted, (ACCEL if wanted > walker.moving else DECEL) * delta)
	var travel := walker.moving * delta
	var step_to := walker.position + walker.heading * travel
	if _inside_a_body(step_to + walker.heading * 0.35) or _blocked_by_car(walker):
		# مركبة في طريقه: لا يمشي خلالها. يدور حول طرفها إن وجد منفذاً، وإلا انتظر.
		var around := _way_around(walker, maxf(travel, walker.speed * delta))
		if around != Vector2.ZERO and not _clear(walker, walker.position + around):
			around = Vector2.ZERO
		walker.waiting = around == Vector2.ZERO
		if walker.waiting:
			walker.moving = 0.0
		else:
			walker.position += around
			walker.moving = around.length() / delta if delta > 0.0 else 0.0
			# يبقى على الخط الجانبي الذي بلغه حتى يتجاوز المركبة، ثم يعود إلى يمين مسيره بالتدريج.
			walker.lane = (walker.position - start).dot(side)
			walker.lane_goal = walker.lane
			walker._replan = 0.5
		walker.on_road = crossing_now and _between_kerbs(walker)
		return
	walker.detour = 0.0
	if travel > 0.0 and not _clear(walker, step_to):
		step_to = walker.position + _slide(walker, walker.heading * travel)
	if travel > 0.0 and step_to.is_equal_approx(walker.position):
		# شخص أو شيء في الخطوة نفسها ولا منفذ بجانبه: يقف، وإن طال وقوفه تنحّى إلى يمينه ليفسح الطريق.
		walker.moving = 0.0
		walker.blocked_s += delta
		if walker.blocked_s > BLOCKED_YIELD_S:
			walker.blocked_s = 0.0
			walker.yield_s = YIELD_S
			walker._replan = 0.0
			if along > length - ARRIVE_NEAR:
				_arrive(walker)
				return
	else:
		walker.blocked_s = 0.0
		walker.position = step_to
	walker.waiting = walker.moving < 0.05
	if (walker.position - start).dot(along_dir) >= length - 0.02:
		_arrive(walker)
	walker.on_road = crossing_now and _between_kerbs(walker)
	if walker.on_road:
		_check_danger(walker)
	else:
		walker._warned = false


## كم يتسع الرصيف (أو ممر العبور) جانبياً حول خط مسيره.
func _room(walker: Walker, leg: String) -> float:
	if leg == SIDEWALK:
		return maxf(float(walker.crossing.get("sidewalk", 2.0)) * 0.5 - SIDE_ROOM, 0.0)
	return CROSSING_ROOM


## أي موضع جانبي يمشي فيه: على يمينه ما خلا الطريق، وإلا حيث لا يعترضه عائق ولا شخص قادم أو واقف.
func _choose_lane(walker: Walker, start: Vector2, along_dir: Vector2, side: Vector2, along: float, length: float, room: float) -> float:
	var keep := clampf(KEEP_RIGHT, -room, room)
	if walker.yield_s > 0.0:
		keep = room
	var best := keep
	var best_cost := INF
	var tried := {}
	for step: int in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5]:
		var lane := clampf(keep + step * 0.35, -room, room)
		var key := roundi(lane * 100.0)
		if tried.has(key):
			continue
		tried[key] = true
		var cost := absf(lane - keep) + absf(lane - walker.lane) * 0.6
		cost += _lane_trouble(walker, start, along_dir, side, along, length, lane)
		if cost < best_cost:
			best_cost = cost
			best = lane
	return best


## ما يعترض موضعاً جانبياً أمامه: عائق ثابت على خط مسيره، أو شخص قادم نحوه أو واقف فيه.
## من يمشي في اتجاهه بسرعته لا يعترضه (يمشي خلفه).
func _lane_trouble(walker: Walker, start: Vector2, along_dir: Vector2, side: Vector2, along: float, length: float, lane: float) -> float:
	var trouble := 0.0
	for ahead: float in [0.5, 1.1, 1.7, 2.3]:
		if along + ahead > length + 0.4:
			break
		if obstacles.blocks(start + along_dir * (along + ahead) + side * lane, THING_MARGIN + 0.05):
			trouble += 60.0 / ahead
			break
	for other: Walker in _nearby(walker.position, LOOK_AHEAD + 1.0):
		if other == walker:
			continue
		var offset := other.position - start
		var ahead := offset.dot(along_dir) - along
		if ahead < -0.2 or ahead > LOOK_AHEAD:
			continue
		var wide := PERSON_GAP + (0.7 if other.down else 0.12)
		if absf(offset.dot(side) - lane) >= wide:
			continue
		var same_way := not other.down and other.facing.dot(along_dir) > 0.6 and other.pace > 0.3
		if same_way and other.pace >= walker.speed - 0.2:
			continue
		trouble += (5.0 if same_way else 24.0) / maxf(ahead, 0.3)
	for person: Vector2 in staff:
		var offset := person - start
		var ahead := offset.dot(along_dir) - along
		if ahead > -0.2 and ahead < LOOK_AHEAD and absf(offset.dot(side) - lane) < STAFF_GAP + 0.1:
			trouble += 24.0 / maxf(ahead, 0.3)
	return trouble


## أقصى سرعة تسمح بها المسافة إلى من يمشي أمامه في ممره وفي اتجاهه: يتبعه ولا يدخل فيه.
## القادم نحوه لا يتبعه (كانا يقفان وجهاً لوجه إلى الأبد): يحيد عنه بموضعه الجانبي وينزلق بجانبه.
func _room_ahead(walker: Walker, start: Vector2, along_dir: Vector2, side: Vector2, along: float) -> float:
	var limit := INF
	var mine := (walker.position - start).dot(side)
	for other: Walker in _nearby(walker.position, 2.0):
		if other == walker or other.down or other.facing.dot(along_dir) < 0.3:
			continue
		var offset := other.position - start
		var ahead := offset.dot(along_dir) - along
		if ahead <= 0.0 or ahead > 1.8 or absf(offset.dot(side) - mine) >= PERSON_GAP:
			continue
		var gap := ahead - PERSON_GAP - 0.1
		limit = minf(limit, 0.0 if gap <= 0.0 else maxf(other.pace, 0.0) + gap * 1.5)
	return limit


## هل يستطيع الوقوف في النقطة: لا عائق ثابت فيها، ولا يقترب فيها من شخص دون PERSON_GAP.
## من كان أقرب من ذلك (دُفع إليه) يُسمح له بكل خطوة تبعده.
func _clear(walker: Walker, point: Vector2) -> bool:
	var thing := obstacles.hit(point, THING_MARGIN)
	if not thing.is_empty() and WalkObstacles.push_out(thing, point, THING_MARGIN).length() \
			>= WalkObstacles.push_out(thing, walker.position, THING_MARGIN).length() - 0.0005:
		return false
	for other: Walker in _nearby(point, PERSON_GAP + 0.5):
		if other == walker:
			continue
		var now := other.position.distance_to(point)
		if now < PERSON_GAP + (0.5 if other.down else 0.0) and now < other.position.distance_to(walker.position) - 0.0005:
			return false
	for person: Vector2 in staff:
		var now := person.distance_to(point)
		if now < STAFF_GAP and now < person.distance_to(walker.position) - 0.0005:
			return false
	return true


## الخطوة المباشرة محجوزة: ينزلق بجانب ما يحجزها (خطوة مائلة)، أو صفر إن لم يجد منفذاً.
func _slide(walker: Walker, step: Vector2) -> Vector2:
	for turn: float in [0.45, -0.45, 0.9, -0.9, 1.35, -1.35]:
		var tried := step.rotated(turn) * cos(turn * 0.5)
		if _clear(walker, walker.position + tried):
			return tried
	return Vector2.ZERO


## رجل المرور أو المسعف اقترب منه: يتنحّى عنه خطوة بعد خطوة، ولا يتنحّى إلى جدار أو شخص.
func _makes_way_for_staff(walker: Walker, delta: float) -> bool:
	for person: Vector2 in staff:
		var offset := walker.position - person
		var distance := offset.length()
		if distance >= STAFF_GAP:
			continue
		var away := offset / distance if distance > 0.01 else RoadNetwork.right_of(walker.heading)
		for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2]:
			var step := away.rotated(turn) * STEP_ASIDE_SPEED * delta
			if _clear(walker, walker.position + step):
				walker.position += step
				walker.heading = step.normalized()
				break
		walker.moving = 0.0
		walker.waiting = false
		return true
	return false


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
		# إلى الجنب الأقرب، إلا أن يكون هناك جدار أو عمود وهو أمام السيارة: فيمرّ أمامها إلى الجنب الآخر.
		var beside := half.x + STRIKE_MARGIN + 0.05
		var near_spot: Vector2 = (body.position as Vector2) + heading * along + side * out * beside
		var far_spot: Vector2 = (body.position as Vector2) + heading * along - side * out * beside
		if absf(along) > half.y - 0.2 and obstacles.blocks(near_spot, THING_MARGIN) and not obstacles.blocks(far_spot, THING_MARGIN):
			out = -out
		# يخرج من أمام السيارة (أو خلفها) أولاً، ويمشي إلى جنبها.
		var ends := half.y + STRIKE_MARGIN + 0.02
		if absf(along) > half.y - 0.2:
			walker.position += heading * (signf(along) * ends - along)
		walker.position += side * out * minf(STEP_ASIDE_SPEED * delta, maxf(beside - across * out, 0.0))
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
		if obstacle.get("person", false):
			continue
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
	walker.started = false
	walker.blocked_s = 0.0
	walker._replan = 0.0
	# موضعه الجانبي يُقرأ من جديد على المقطع التالي: لا يقفز إلى خط المسير.
	var start := walker.points[walker.index]
	var end := walker.points[walker.target_index()]
	if start.distance_to(end) > 0.01:
		var room := _room(walker, walker.current_leg())
		walker.lane = clampf((walker.position - start).dot(RoadNetwork.right_of((end - start).normalized())), -room, room)
		walker.lane_goal = walker.lane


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
			# رجل المرور والمسعف ليسا مركبة: من يقف قربهما يتنحّى عنهما (staff) ولا ينتظرهما.
			if obstacle.get("person", false):
				continue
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
		if obstacle.get("person", false):
			continue
		var velocity: Vector2 = obstacle.get("velocity", Vector2.ZERO)
		if (obstacle.position as Vector2).distance_to(walker.position) < DANGER_DISTANCE and velocity.length() > DANGER_SPEED:
			walker._warned = true
			walker.frozen = FREEZE_S
			endangered.emit(walker)
			return
