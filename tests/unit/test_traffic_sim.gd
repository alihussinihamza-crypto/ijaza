extends GutTest
## محاكاة المرور: اختبار معيار القبول (دقائق من المرور بلا تعلّق ولا تداخل) وقواعد التقاطعات.

const STEP := 1.0 / 20.0
const Kind := LaneSegment.Kind

var _network: RoadNetwork
var _sim: TrafficSim


func before_each() -> void:
	_network = RoadNetwork.new()
	_network.build(ContentDB.get_doc("residential"), ContentDB.get_doc("road_pieces"))
	_sim = TrafficSim.new()
	_sim.setup(_network, ContentDB.get_records("traffic_vehicles"), 14, 0.25, 7)


func _run(seconds: float, each_step: Callable = Callable()) -> void:
	var steps := int(seconds / STEP)
	for i in steps:
		_sim.step(STEP)
		if each_step.is_valid():
			each_step.call()


func _lane(row: int, col: int, arm: String, direction: String, index: int = 0) -> LaneSegment:
	return _network.tiles[Vector2i(row, col)].arms[arm][direction][index]


func _connector(row: int, col: int, from_arm: String, to_arm: String, lane: int = 0) -> LaneSegment:
	for connector: LaneSegment in (_network.tiles[Vector2i(row, col)].junction as RoadJunction).connectors:
		if connector.arm == from_arm and connector.lane_index == lane and connector.next[0].arm == to_arm:
			return connector
	return null


## يضع مركبة واحدة على مسار بسرعة ووجهة محددتين.
func _place(segment: LaneSegment, at_s: float, speed: float, route: LaneSegment = null) -> TrafficAgent:
	var agent := _sim._spawn(segment, at_s, speed)
	agent.desired_factor = 1.0
	agent.spec = {"size": [1.7, 1.45, 4.4]}
	if route != null:
		agent.route_next = route
	return agent


func test_ten_minutes_of_traffic_without_gridlock_or_overlap() -> void:
	_sim.populate()
	assert_eq(_sim.agents.size(), 14, "the map starts with its full traffic")
	var worst := {"stationary": 0.0, "overlap": 0.0, "conflicts": 0, "moving_samples": 0, "samples": 0}
	var check := func() -> void:
		for agent in _sim.agents:
			worst.stationary = maxf(worst.stationary, agent.stationary_time)
			worst.samples += 1
			if agent.speed > 1.0:
				worst.moving_samples += 1
		for segment in _network.segments:
			for i in segment.vehicles.size():
				for j in range(i + 1, segment.vehicles.size()):
					var a: TrafficAgent = segment.vehicles[i]
					var b: TrafficAgent = segment.vehicles[j]
					worst.overlap = maxf(worst.overlap, (a.length + b.length) * 0.5 - absf(a.s - b.s))
			if segment.kind == Kind.CONNECTOR and not segment.vehicles.is_empty():
				for conflict in segment.conflicts:
					if not conflict.vehicles.is_empty():
						worst.conflicts += 1
	_run(600.0, check)
	gut.p("10 min: spawned %d, exited %d, on the map %d, longest stop %.0f s, moving %.0f%% of the time" % [
		_sim.spawned, _sim.exited, _sim.agents.size(), worst.stationary,
		100.0 * worst.moving_samples / maxf(worst.samples, 1)])
	assert_eq(_sim.gridlock_removals, 0, "no vehicle had to be removed for being stuck")
	assert_lt(worst.stationary, 90.0, "no vehicle stands still longer than two signal cycles")
	assert_lt(worst.overlap, 0.3, "vehicles never overlap on a lane")
	assert_eq(worst.conflicts, 0, "two vehicles are never on crossing paths inside a junction")
	assert_gt(_sim.exited, 30, "traffic flows through the map")
	assert_gt(float(worst.moving_samples) / worst.samples, 0.5, "vehicles are moving most of the time")
	assert_between(_sim.agents.size(), 10, 14, "the map stays populated")
	for segment in _network.segments:
		assert_gte(segment.claims, 0, "junction claims never go negative")


func test_heavier_traffic_and_other_seeds_still_flow() -> void:
	for random_seed in [1, 2, 3]:
		var network := RoadNetwork.new()
		network.build(ContentDB.get_doc("residential"), ContentDB.get_doc("road_pieces"))
		var sim := TrafficSim.new()
		sim.setup(network, ContentDB.get_records("traffic_vehicles"), 22, 0.6, random_seed)
		sim.populate()
		for i in int(300.0 / STEP):
			sim.step(STEP)
		assert_eq(sim.gridlock_removals, 0, "seed %d: no gridlock with 22 vehicles" % random_seed)
		assert_gt(sim.exited, 10, "seed %d: traffic flows" % random_seed)


func test_vehicle_stops_at_red_and_goes_on_green() -> void:
	var lane := _lane(2, 3, "n", "in")
	var lights: SignalController = lane.junction.lights
	# الشارع الرئيسي أخضر عند الصفر، فالفرعي أحمر.
	assert_eq(lights.state_for("n"), SignalController.State.RED)
	var agent := _place(lane, 2.0, 6.0, _connector(2, 3, "n", "s"))
	_run(8.0)
	assert_eq(agent.segment, lane, "still on the approach")
	assert_lt(agent.speed, 0.1, "stopped")
	assert_almost_eq(agent.front(), lane.stop_s, 1.2, "stopped at the stop line, before the crossing")
	assert_lt(agent.front(), lane.stop_s + 0.2, "not past the line")
	while lights.state_for("n") != SignalController.State.GREEN:
		_sim.step(STEP)
	_run(6.0)
	assert_ne(agent.segment, lane, "moved off after the light turned green")


func test_vehicle_follows_a_slower_one_without_hitting_it() -> void:
	var lane := _lane(1, 1, "n", "in")
	var leader := _place(lane, 14.0, 0.0)
	leader.crashed_timer = 60.0
	var follower := _place(lane, 1.0, 6.0)
	_run(8.0)
	assert_lt(follower.speed, 0.1)
	var between := leader.rear() - follower.front()
	assert_between(between, 0.3, 3.5, "stops a short gap behind")


func test_side_street_stops_then_waits_for_main_road_traffic() -> void:
	var minor := _lane(2, 1, "n", "in")
	var agent := _place(minor, 2.0, 6.0, _connector(2, 1, "n", "w"))
	# سيل من المركبات على الشارع الرئيسي يمر أمام الفرعي.
	var main := _lane(2, 1, "e", "in", 1)
	var passing := _place(main, 1.0, 14.0, _connector(2, 1, "e", "w", 1))
	var entered_while_passing := false
	var stopped_first := false
	for i in int(10.0 / STEP):
		_sim.step(STEP)
		if agent.segment == minor and agent.has_stopped:
			stopped_first = true
		var passing_is_crossing := passing.segment.cell == minor.cell and passing.segment.kind != Kind.ARM_OUT
		if agent.segment != minor and passing_is_crossing:
			entered_while_passing = true
	assert_true(stopped_first, "comes to a stop at the main road")
	assert_almost_eq(agent.front(), minor.stop_s, 2.0, "at the stop line") if agent.segment == minor else pass_test("already pulled out")
	assert_false(entered_while_passing, "does not pull out in front of main road traffic")
	_run(10.0)
	assert_ne(agent.segment, minor, "pulls out once the road is clear")


func test_left_turn_waits_for_oncoming_traffic() -> void:
	var lights: SignalController = _lane(2, 3, "w", "in").junction.lights
	assert_eq(lights.state_for("w"), SignalController.State.GREEN)
	var turning := _place(_lane(2, 3, "w", "in", 0), 6.0, 5.0, _connector(2, 3, "w", "n"))
	var oncoming := _place(_lane(2, 3, "e", "in", 0), 4.0, 12.0, _connector(2, 3, "e", "w", 0))
	var crossing := Vector2i(2, 3)
	var both_inside := false
	for i in int(8.0 / STEP):
		_sim.step(STEP)
		var turning_inside := turning.segment.kind == Kind.CONNECTOR and turning.segment.cell == crossing
		var oncoming_inside := oncoming.segment.kind == Kind.CONNECTOR and oncoming.segment.cell == crossing
		if turning_inside and oncoming_inside:
			both_inside = true
	assert_false(both_inside, "the left turn waits for the oncoming car to clear")
	assert_ne(turning.segment.kind, Kind.ARM_IN, "then completes its turn")


func test_traffic_stops_for_the_players_car_and_moves_on_when_it_leaves() -> void:
	var lane := _lane(1, 1, "n", "in")
	var agent := _place(lane, 1.0, 6.0)
	var blocker := {"position": lane.position_at(14.0), "velocity": Vector2.ZERO, "radius": 2.2}
	_sim.obstacles = [blocker]
	_run(8.0)
	assert_lt(agent.speed, 0.1, "stops behind the player's car")
	assert_lt(agent.front(), 14.0 - 2.2, "without touching it")
	_sim.obstacles = []
	_run(4.0)
	assert_gt(agent.speed, 3.0, "drives on once the way is clear")


## منعطف الحي ضيق (نصف قطره الداخلي 3.8 م): مقدمة مركبة طولها خمسة أمتار تكنس المسار المقابل فيه.
func test_a_long_vehicle_waits_for_the_player_coming_round_a_tight_bend() -> void:
	var into_bend := _lane(0, 5, "w", "in")
	var inner := _connector(0, 5, "w", "s")
	var outer := _connector(0, 5, "s", "w")
	# سيارة اللاعب على القوس الخارجي في منتصف المنعطف، مائلة إلى الداخل قليلاً كما يقطعه المتعلّم.
	var middle := outer.position_at(outer.length * 0.5)
	var player := {"position": middle.move_toward(inner.position_at(inner.length * 0.5), 0.8), "velocity": Vector2.ZERO, "radius": 2.2}
	_sim.obstacles = [player]
	var minibus := _place(into_bend, 1.0, 5.0, inner)
	minibus.spec = {"size": [2.0, 1.9, 5.0]}
	minibus.length = 5.0
	_run(8.0)
	assert_eq(minibus.segment, into_bend, "the minibus has not entered the bend")
	assert_lt(minibus.speed, 0.1, "it waits for the car in the opposite lane to clear")
	_sim.obstacles = []
	_run(6.0)
	assert_ne(minibus.segment, into_bend, "and goes once the bend is clear")


func test_a_car_does_not_wait_for_the_opposite_lane_of_a_bend() -> void:
	var into_bend := _lane(0, 5, "w", "in")
	var outer := _connector(0, 5, "s", "w")
	var inner := _connector(0, 5, "w", "s")
	var middle := outer.position_at(outer.length * 0.5)
	_sim.obstacles = [{"position": middle.move_toward(inner.position_at(inner.length * 0.5), 0.8), "velocity": Vector2.ZERO, "radius": 2.2}]
	var car := _place(into_bend, 1.0, 5.0, inner)
	_run(8.0)
	assert_ne(car.segment, into_bend, "a car fits in its own lane round the bend")


func test_traffic_ignores_a_car_parked_off_the_lane() -> void:
	var lane := _lane(1, 1, "n", "in")
	var agent := _place(lane, 1.0, 6.0)
	# سيارة واقفة في شريط الوقوف بجانب المسار.
	_sim.obstacles = [{"position": lane.position_at(8.0) + Vector2(3.2, 0), "velocity": Vector2.ZERO, "radius": 2.2}]
	_run(2.0)
	assert_gt(agent.speed, 4.0)


func test_traffic_stops_for_a_pedestrian_on_the_road() -> void:
	var lane := _lane(1, 3, "s", "out")
	var agent := _place(lane, 1.0, 7.0)
	var walker := lane.position_at(12.0)
	_sim.pedestrians_on_road = [walker]
	_run(6.0)
	assert_lt(agent.speed, 0.1)
	assert_lt(agent.front(), 12.0 - 1.0, "stops well short of the pedestrian")
	_sim.pedestrians_on_road = []
	_run(3.0)
	assert_gt(agent.speed, 2.0)


func test_pedestrian_may_cross_only_when_traffic_can_stop() -> void:
	var lane := _lane(2, 0, "w", "in", 0)
	var point := lane.position_at(13.0)
	assert_true(_sim.can_cross(point, 8.0, 5.0), "an empty road is safe")
	var agent := _place(lane, 4.0, 15.0)
	assert_false(_sim.can_cross(point, 8.0, 5.0), "a fast car nine metres away cannot stop")
	agent.speed = 2.0
	assert_true(_sim.can_cross(point, 8.0, 5.0), "a slow car can")
	agent.s = 20.0
	assert_true(_sim.can_cross(point, 8.0, 5.0), "a car that has passed is no threat")


func test_slows_down_for_a_speed_bump() -> void:
	var lane := _lane(1, 5, "n", "in")
	var zone := lane.slow_zones[0]
	var agent := _place(lane, 0.5, 8.0)
	var speed_in_zone := INF
	for i in int(6.0 / STEP):
		_sim.step(STEP)
		if agent.segment == lane and agent.s > zone.x and agent.s < zone.y:
			speed_in_zone = minf(speed_in_zone, agent.speed)
	assert_lt(speed_in_zone * 3.6, RoadNetwork.BUMP_SPEED_KMH + 3.0, "crawls over the bump")


func test_taxis_and_minibuses_sometimes_stop_for_passengers() -> void:
	_sim.chaos = 1.0
	_sim.populate()
	var paused := 0
	var hazards := 0
	for i in int(240.0 / STEP):
		_sim.step(STEP)
		for agent in _sim.agents:
			if agent.pause_timer > 0.0:
				paused += 1
				assert_true(agent.spec.get("stops_for_passengers", false), "only taxis and minibuses do it")
				if agent.hazards():
					hazards += 1
	assert_gt(paused, 0, "it happens at full chaos")
	assert_eq(hazards, paused, "they show their hazard lights while stopped")
	assert_eq(_sim.gridlock_removals, 0)


func test_no_passenger_stops_when_chaos_is_zero() -> void:
	_sim.chaos = 0.0
	_sim.populate()
	var paused := 0
	var silent_turns := 0
	for i in int(120.0 / STEP):
		_sim.step(STEP)
		for agent in _sim.agents:
			if agent.pause_timer > 0.0:
				paused += 1
			if not agent.signals_turns:
				silent_turns += 1
	assert_eq(paused, 0)
	assert_eq(silent_turns, 0, "every driver signals when chaos is zero")


func test_indicator_follows_the_planned_turn() -> void:
	var agent := _place(_lane(2, 3, "w", "in", 0), 2.0, 5.0, _connector(2, 3, "w", "n"))
	agent.signals_turns = true
	assert_eq(agent.indicator(), 1, "left turn ahead")
	agent.route_next = _connector(2, 3, "w", "e", 0)
	assert_eq(agent.indicator(), 0, "straight on")
	var right := _place(_lane(2, 3, "w", "in", 1), 2.0, 5.0, _connector(2, 3, "w", "s", 1))
	right.signals_turns = true
	assert_eq(right.indicator(), -1)


func test_a_crashed_vehicle_stands_with_hazards_then_carries_on() -> void:
	var agent := _place(_lane(2, 0, "w", "in", 0), 2.0, 8.0)
	_sim.mark_crashed(agent, 3.0)
	_run(1.0)
	assert_eq(agent.speed, 0.0)
	assert_true(agent.hazards())
	_run(5.0)
	assert_gt(agent.speed, 2.0)
	assert_false(agent.hazards())


func test_same_seed_gives_the_same_traffic() -> void:
	var first := _positions_after(60.0, 5)
	var second := _positions_after(60.0, 5)
	assert_eq(first, second)
	assert_ne(first, _positions_after(60.0, 6), "another seed gives different traffic")


func _positions_after(seconds: float, random_seed: int) -> Array:
	var network := RoadNetwork.new()
	network.build(ContentDB.get_doc("residential"), ContentDB.get_doc("road_pieces"))
	var sim := TrafficSim.new()
	sim.setup(network, ContentDB.get_records("traffic_vehicles"), 10, 0.3, random_seed)
	sim.populate()
	for i in int(seconds / STEP):
		sim.step(STEP)
	var result: Array = []
	for agent in sim.agents:
		result.append([agent.segment.id, snappedf(agent.s, 0.01)])
	return result
