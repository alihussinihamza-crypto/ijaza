class_name TrafficSim
extends RefCounted
## محاكاة المرور: منطق خالص بلا رسم ولا فيزياء، ليُختبَر دقائق طويلة في ثوانٍ.
## كل مركبة تتبع مسارها، تحافظ على مسافة ممن أمامها، تقف عند الأحمر، وتعطي الأسبقية في التقاطع.
## التقاطع يُحجز وصلةً وصلة: لا تدخل مركبة وصلة تتعارض مع وصلة محجوزة.

signal agent_added(agent: TrafficAgent)
signal agent_removed(agent: TrafficAgent)

const LOOKAHEAD := 55.0
## أقصى عدد مقاطع تنظر المركبة عبرها (القطع المستقيمة قصيرة: ذراع، صندوق، ذراع).
const MAX_HOPS := 14
## مركبة أطول من هذا تحتاج في المنعطف عرضاً إضافياً بهذا المقدار على جانبَي مسارها.
const LONG_VEHICLE := 4.8
const LONG_SWING := 1.5
const NO_UTURN_ABOVE := 17.0
const MAX_ACCEL := 1.9
const COMFORT_BRAKE := 2.6
const HARD_BRAKE := 7.0
const TIME_GAP := 1.3
const VEHICLE_GAP := 2.0
const LINE_GAP := 0.5
const ANTICIPATE_BRAKE := 1.6
## عرض الممر الذي تُعدّ فيه سيارة اللاعب أو الماشي عائقاً أمام المركبة.
const OBSTACLE_CORRIDOR := 2.0
const PEDESTRIAN_CORRIDOR := 2.4
const PEDESTRIAN_GAP := 2.2
const QUEUE_DISTANCE := 25.0
const PATIENCE_S := 20.0
const GRIDLOCK_S := 120.0
const SPAWN_CLEAR := 16.0
const SPAWN_INTERVAL := 1.5
const TURN_WEIGHTS := {
	LaneSegment.Turn.STRAIGHT: 6.0, LaneSegment.Turn.RIGHT: 2.5,
	LaneSegment.Turn.LEFT: 2.0, LaneSegment.Turn.UTURN: 0.4,
}
const TURN_RANK := {
	LaneSegment.Turn.STRAIGHT: 3, LaneSegment.Turn.RIGHT: 2,
	LaneSegment.Turn.LEFT: 1, LaneSegment.Turn.UTURN: 0,
}

var network: RoadNetwork
var agents: Array[TrafficAgent] = []
var target_count := 0
## معامل «الفوضى الواقعية» من 0 إلى 1: وقوف مفاجئ لتحميل راكب، وانعطاف بلا إشارة.
var chaos := 0.25
var time := 0.0
## عوائق من خارج المحاكاة (سيارة اللاعب): position و velocity (Vector2) و radius.
var obstacles: Array[Dictionary] = []
## مواضع المشاة الموجودين على الطريق الآن.
var pedestrians_on_road: Array[Vector2] = []
var spawned := 0
var exited := 0
## مركبات أُزيلت لأنها علقت طويلاً. يجب أن يبقى صفراً.
var gridlock_removals := 0

var _specs: Array = []
var _rng := RandomNumberGenerator.new()
var _next_id := 0
var _spawn_timer := 0.0


func setup(road_network: RoadNetwork, vehicle_specs: Array, count: int, chaos_level: float, random_seed: int = 1) -> void:
	network = road_network
	_specs = vehicle_specs
	target_count = count
	chaos = chaos_level
	_rng.seed = random_seed


## يوزّع المركبات على الشبكة عند البدء، واحدة على الأكثر في كل مقطع.
func populate() -> void:
	var places: Array[LaneSegment] = []
	for segment in network.segments:
		if segment.kind != LaneSegment.Kind.CONNECTOR and segment.length > 10.0:
			places.append(segment)
	_shuffle(places)
	for segment in places:
		if agents.size() >= target_count:
			break
		if not _point_is_clear(segment.position_at(segment.length * 0.4), 12.0):
			continue
		_spawn(segment, segment.length * 0.4, 0.0)


func step(delta: float) -> void:
	time += delta
	for junction in network.junctions:
		if junction.lights != null:
			junction.lights.advance(delta)
	for agent in agents.duplicate():
		_update(agent, delta)
	_spawn_timer += delta
	if agents.size() < target_count and _spawn_timer >= SPAWN_INTERVAL:
		_spawn_timer = 0.0
		_spawn_at_an_entry()


## يُستدعى حين تصدم سيارة اللاعب مركبة: تقف وتشعل أضواء التحذير ثم تكمل.
func mark_crashed(agent: TrafficAgent, seconds: float = 6.0) -> void:
	agent.crashed_timer = seconds
	agent.speed = 0.0


## هل يستطيع ماشٍ العبور عند نقطة الآن؟ half_width نصف عرض الطريق، و margin مسافة أمان إضافية.
## كل مركبة قادمة يجب أن تكون قادرة على التوقف براحة قبل النقطة، أو واقفة.
func can_cross(point: Vector2, half_width: float, margin: float) -> bool:
	for agent in agents:
		var ahead := _distance_along_route(agent, point, half_width)
		if ahead == INF:
			continue
		var gap := ahead - agent.length * 0.5
		if gap < -1.0:
			continue
		if agent.speed < 0.5 and gap > 2.5:
			continue
		if gap < agent.speed * agent.speed / (2.0 * COMFORT_BRAKE) + margin:
			return false
	return true


func _update(agent: TrafficAgent, delta: float) -> void:
	if agent.crashed_timer > 0.0:
		agent.crashed_timer -= delta
		agent.speed = 0.0
		agent.acceleration = 0.0
		return
	var segment := agent.segment
	var factor := agent.desired_factor
	var wanted := segment.limit_at(agent.s) * factor
	# التمهّل مسبقاً لمطب أو لمقطع أبطأ قادم.
	var zone := segment.next_slow_zone(agent.front())
	if zone.x < INF:
		wanted = minf(wanted, sqrt(zone.y * zone.y + 2.0 * ANTICIPATE_BRAKE * zone.x))
	# وما بعده على الطريق: من يسير بسرعة الطريق السريع يحتاج أكثر من مقطع واحد ليخفّف لسيطرة أو استدارة.
	var to_next := maxf(segment.length - agent.s, 0.0)
	var upcoming := agent.route_next
	var looked := 0
	while upcoming != null and to_next < _sight(agent) and looked < MAX_HOPS:
		var limit := upcoming.speed_limit * factor
		wanted = minf(wanted, sqrt(limit * limit + 2.0 * ANTICIPATE_BRAKE * to_next))
		for slow: Vector3 in upcoming.slow_zones:
			var reach := maxf(to_next + slow.x - agent.length * 0.5, 0.0)
			wanted = minf(wanted, sqrt(slow.z * slow.z + 2.0 * ANTICIPATE_BRAKE * reach))
		to_next += upcoming.length
		upcoming = _following(agent, upcoming)
		looked += 1

	# أقرب ما يجب التوقف خلفه: [المسافة، سرعته، المسافة الدنيا المطلوبة].
	var gap := INF
	var lead_speed := 0.0
	var keep := VEHICLE_GAP

	# 1. المركبات أمامها على مسارها.
	var offset := -agent.s
	var chain := segment
	var hops := 0
	while chain != null and offset < _sight(agent) and hops < MAX_HOPS:
		for other: TrafficAgent in chain.vehicles:
			if other == agent:
				continue
			var ahead := offset + other.s
			if ahead <= 0.0:
				continue
			var between := ahead - other.length * 0.5 - agent.length * 0.5
			if between < gap:
				gap = between
				lead_speed = other.speed
				keep = VEHICLE_GAP
		offset += chain.length
		chain = _following(agent, chain)
		hops += 1

	# 2. خط التوقف عند التقاطع.
	if segment.kind == LaneSegment.Kind.ARM_IN and agent.claimed == null and agent.route_next != null:
		var to_line := segment.stop_s - agent.front()
		if agent.arrival_time < 0.0 and to_line < QUEUE_DISTANCE:
			agent.arrival_time = time
		if to_line < 1.5 and agent.speed < 0.3:
			agent.has_stopped = true
		var deciding := to_line < maxf(6.0, agent.speed * agent.speed / (2.0 * COMFORT_BRAKE) + 5.0)
		if deciding and _permits(agent, agent.route_next, to_line):
			agent.claimed = agent.route_next
			agent.claimed.claims += 1
		else:
			var line_gap := maxf(to_line, 0.0)
			if line_gap < gap:
				gap = line_gap
				lead_speed = 0.0
				keep = LINE_GAP

	# 3. سيارة اللاعب والمشاة.
	for obstacle in obstacles:
		var ahead := _distance_along_route(agent, obstacle.position, OBSTACLE_CORRIDOR)
		if ahead == INF or ahead <= 0.0:
			continue
		var between: float = ahead - agent.length * 0.5 - float(obstacle.get("radius", 2.2))
		if between < gap:
			gap = between
			lead_speed = maxf((obstacle.get("velocity", Vector2.ZERO) as Vector2).dot(agent.direction()), 0.0)
			keep = VEHICLE_GAP
	for walker in pedestrians_on_road:
		var ahead := _distance_along_route(agent, walker, PEDESTRIAN_CORRIDOR)
		if ahead == INF or ahead <= 0.0:
			continue
		var between := ahead - agent.length * 0.5 - PEDESTRIAN_GAP
		if between < gap:
			gap = between
			lead_speed = 0.0
			keep = LINE_GAP

	# 4. وقوف مفاجئ لتحميل راكب (تاكسي وحافلة صغيرة).
	agent.pause_cooldown = maxf(agent.pause_cooldown - delta, 0.0)
	if agent.pause_timer > 0.0:
		agent.pause_timer -= delta
		gap = minf(gap, 0.0)
		lead_speed = 0.0
		keep = LINE_GAP
	elif _may_pick_up_passenger(agent) and _rng.randf() < chaos * 0.03 * delta:
		agent.pause_timer = _rng.randf_range(4.0, 7.0)
		agent.pause_cooldown = 45.0

	# نموذج «السائق الذكي» (IDM): تسارع حرّ ناقص حدّ يكبر كلما ضاقت المسافة.
	var speed := agent.speed
	var acceleration := MAX_ACCEL * (1.0 - pow(speed / maxf(wanted, 0.1), 4.0))
	if gap < INF:
		var closing := speed * (speed - lead_speed) / (2.0 * sqrt(MAX_ACCEL * COMFORT_BRAKE))
		var needed := keep + maxf(speed * TIME_GAP + closing, 0.0)
		var ratio := needed / maxf(gap, 0.05)
		acceleration -= MAX_ACCEL * ratio * ratio
	acceleration = clampf(acceleration, -HARD_BRAKE, MAX_ACCEL)
	speed = maxf(speed + acceleration * delta, 0.0)
	if gap < INF and gap <= 0.05:
		speed = 0.0
	agent.acceleration = acceleration
	agent.speed = speed
	agent.s += speed * delta
	agent.stationary_time = agent.stationary_time + delta if speed < 0.2 else 0.0

	_advance_to_next_segments(agent)
	if agent.claimed != null and agent.segment.kind == LaneSegment.Kind.ARM_OUT and agent.rear() > 0.5:
		_release(agent)
	if agent.stationary_time > GRIDLOCK_S and agent.pause_timer <= 0.0 and not _near_obstacle(agent, 40.0):
		# صمام أمان: مركبة علقت دقيقتين بعيداً عن اللاعب تُزال. الاختبارات تتحقق أنه لا يحدث.
		gridlock_removals += 1
		_remove(agent)


func _advance_to_next_segments(agent: TrafficAgent) -> void:
	while agent.s > agent.segment.length:
		var following := agent.route_next
		if following == null:
			exited += 1
			_remove(agent)
			return
		if following.kind == LaneSegment.Kind.CONNECTOR and agent.claimed != following:
			# لم يُؤذَن لها بالدخول: تبقى عند نهاية مسارها.
			agent.s = agent.segment.length
			agent.speed = 0.0
			return
		agent.segment.vehicles.erase(agent)
		agent.s -= agent.segment.length
		agent.segment = following
		following.vehicles.append(agent)
		if following.kind == LaneSegment.Kind.ARM_IN:
			agent.arrival_time = -1.0
			agent.has_stopped = false
		_choose_route(agent)


## المقطع التالي على طريق المركبة، أو null إن كان الاختيار بعده لم يُحسم.
## مدى نظر المركبة أمامها: يكفيها لتقف براحة من سرعتها الآن (على الطريق السريع أبعد من LOOKAHEAD).
func _sight(agent: TrafficAgent) -> float:
	return maxf(LOOKAHEAD, agent.speed * agent.speed / (2.0 * COMFORT_BRAKE) + 25.0)


func _following(agent: TrafficAgent, segment: LaneSegment) -> LaneSegment:
	if segment == agent.segment:
		return agent.route_next
	return segment.next[0] if segment.next.size() == 1 else null


## بُعد نقطة أمام المركبة على طريقها بالمتر من مركزها، أو INF إن لم تكن في ممرها.
func _distance_along_route(agent: TrafficAgent, point: Vector2, corridor: float) -> float:
	var offset := -agent.s
	var chain := agent.segment
	var hops := 0
	while chain != null and offset < _sight(agent) and hops < MAX_HOPS:
		var hit := chain.project(point)
		# المركبة الطويلة تكنس في المنعطف الضيق مساحة أعرض من مسارها: مقدمتها تدخل المسار المقابل.
		# فتنتظر من فيه (كانت الحافلة الصغيرة تصدم سيارة اللاعب في منعطف الحي وهو في مساره).
		var swing := LONG_SWING if agent.length > LONG_VEHICLE and chain.kind == LaneSegment.Kind.CONNECTOR \
			and chain.turn != LaneSegment.Turn.STRAIGHT else 0.0
		if hit.y <= corridor + swing:
			var ahead := offset + hit.x
			if ahead > 0.0:
				return ahead
		offset += chain.length
		chain = _following(agent, chain)
		hops += 1
	return INF


## هل يُسمح للمركبة بدخول الوصلة الآن؟
func _permits(agent: TrafficAgent, connector: LaneSegment, to_line: float) -> bool:
	var junction := connector.junction
	if not _light_allows(agent, to_line):
		return false
	if agent.segment.is_minor and not agent.has_stopped:
		# الخارج من فرعي إلى رئيسي يتوقف أولاً.
		return false
	# مخرج الوصلة يجب أن يتسع للمركبة، حتى لا تقف داخل التقاطع.
	var out_lane := connector.next[0]
	for other: TrafficAgent in out_lane.vehicles:
		if other.rear() < agent.length + 2.5 and other.speed < 1.5:
			return false
	for obstacle in obstacles:
		if junction.contains(obstacle.position, 3.0) and connector.project(obstacle.position).y < 2.6:
			return false
	for walker in pedestrians_on_road:
		if connector.project(walker).y < PEDESTRIAN_CORRIDOR:
			return false
	var rank := _rank(agent, connector)
	for conflict in connector.conflicts:
		if conflict.claims > 0:
			return false
		var lane := conflict.previous
		for other: TrafficAgent in lane.vehicles:
			if other == agent or other.claimed != null or other.route_next != conflict:
				continue
			if not _light_allows(other, lane.stop_s - other.front()):
				continue
			if _outranks(other, _rank(other, conflict), agent, rank):
				var distance := lane.stop_s - other.front()
				if distance < maxf(10.0, other.speed * 4.0):
					return false
		# القادمون من القطعة السابقة لم يختاروا وصلتهم بعد: يُفترض أنهم قد يسلكون المتعارضة.
		if _rank_of_connector(conflict) > rank:
			for feeder in lane.feeders:
				for other: TrafficAgent in feeder.vehicles:
					var distance := lane.stop_s + feeder.length - other.front()
					if distance < other.speed * 3.5:
						return false
	return true


func _light_allows(agent: TrafficAgent, to_line: float) -> bool:
	var junction := agent.segment.junction
	if junction == null or junction.lights == null:
		return true
	match junction.lights.state_for(agent.segment.arm):
		SignalController.State.RED:
			return false
		SignalController.State.YELLOW:
			# على الأصفر تكمل فقط إن لم يبقَ ما يكفي للتوقف براحة.
			return to_line < agent.speed * agent.speed / (2.0 * 3.0)
	return true


func _rank_of_connector(connector: LaneSegment) -> int:
	var rank: int = TURN_RANK[connector.turn]
	if connector.junction.control == "stop_minor" and not connector.is_minor:
		rank += 10
	return rank


func _rank(agent: TrafficAgent, connector: LaneSegment) -> int:
	var rank := _rank_of_connector(connector)
	if agent.stationary_time > PATIENCE_S:
		# من انتظر طويلاً يُفسَح له، كما يحدث في الشارع.
		rank += 20
	return rank


func _outranks(a: TrafficAgent, rank_a: int, b: TrafficAgent, rank_b: int) -> bool:
	if rank_a != rank_b:
		return rank_a > rank_b
	var time_a := a.arrival_time if a.arrival_time >= 0.0 else INF
	var time_b := b.arrival_time if b.arrival_time >= 0.0 else INF
	if time_a != time_b:
		return time_a < time_b
	return a.id < b.id


func _may_pick_up_passenger(agent: TrafficAgent) -> bool:
	if not agent.spec.get("stops_for_passengers", false) or agent.pause_cooldown > 0.0 or agent.claimed != null:
		return false
	var segment := agent.segment
	return segment.kind == LaneSegment.Kind.ARM_OUT and agent.s > 4.0 and agent.s < segment.length - 2.0 and agent.speed > 2.0


func _choose_route(agent: TrafficAgent) -> void:
	var options := agent.segment.next
	if agent.segment.speed_limit > NO_UTURN_ABOVE and options.size() > 1:
		# على الطريق السريع لا تستدير مركبات المرور من الفتحة: تختار وجهتها عند ذراع قصير،
		# فلا مسافة لها لتخفّف من مئة إلى سرعة الاستدارة، ومن خلفها يصدمها.
		options = options.filter(func(option: LaneSegment) -> bool: return option.turn != LaneSegment.Turn.UTURN)
	if options.is_empty():
		agent.route_next = null
	elif options.size() == 1:
		agent.route_next = options[0]
	else:
		var total := 0.0
		for option in options:
			total += TURN_WEIGHTS[option.turn]
		var pick := _rng.randf() * total
		agent.route_next = options[options.size() - 1]
		for option in options:
			pick -= TURN_WEIGHTS[option.turn]
			if pick <= 0.0:
				agent.route_next = option
				break
	agent.signals_turns = _rng.randf() >= chaos * 0.4


func _spawn_at_an_entry() -> void:
	var entries := network.entries.duplicate()
	_shuffle(entries)
	for entry: LaneSegment in entries:
		var clear := true
		for other: TrafficAgent in entry.vehicles:
			if other.rear() < SPAWN_CLEAR:
				clear = false
		if clear and _point_is_clear(entry.position_at(3.0), 14.0):
			_spawn(entry, 3.0, entry.speed_limit * 0.6)
			return


func _spawn(segment: LaneSegment, at_s: float, at_speed: float) -> TrafficAgent:
	var agent := TrafficAgent.new()
	agent.id = _next_id
	_next_id += 1
	agent.spec = _pick_spec()
	var size: Array = agent.spec.get("size", [1.7, 1.45, 4.4])
	agent.width = size[0]
	agent.length = size[2]
	var colors: Array = agent.spec.get("colors", ["c9ccd1"])
	agent.color = Color(str(colors[_rng.randi() % colors.size()]))
	agent.desired_factor = float(agent.spec.get("speed_factor", 1.0)) * _rng.randf_range(0.85, 1.05)
	agent.segment = segment
	agent.s = at_s
	agent.speed = at_speed
	segment.vehicles.append(agent)
	_choose_route(agent)
	agents.append(agent)
	spawned += 1
	agent_added.emit(agent)
	return agent


func _pick_spec() -> Dictionary:
	if _specs.is_empty():
		return {}
	var total := 0.0
	for spec: Dictionary in _specs:
		total += float(spec.get("weight", 1.0))
	var pick := _rng.randf() * total
	for spec: Dictionary in _specs:
		pick -= float(spec.get("weight", 1.0))
		if pick <= 0.0:
			return spec
	return _specs[0]


func _release(agent: TrafficAgent) -> void:
	if agent.claimed != null:
		agent.claimed.claims -= 1
		agent.claimed = null


func _remove(agent: TrafficAgent) -> void:
	_release(agent)
	agent.segment.vehicles.erase(agent)
	agents.erase(agent)
	agent_removed.emit(agent)


func _point_is_clear(point: Vector2, radius: float) -> bool:
	for obstacle in obstacles:
		if (obstacle.position as Vector2).distance_to(point) < radius + 10.0:
			return false
	for agent in agents:
		if agent.position().distance_to(point) < radius:
			return false
	return true


func _near_obstacle(agent: TrafficAgent, radius: float) -> bool:
	for obstacle in obstacles:
		if (obstacle.position as Vector2).distance_to(agent.position()) < radius:
			return true
	return false


func _shuffle(items: Array) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var held: Variant = items[i]
		items[i] = items[j]
		items[j] = held
