extends GutTest
# ملاحظة: اختبار وقوف الماشي أمام سيارة واقفة في آخر الملف.
## المشاة: الانتظار عند الحافة، العبور حين يخلو الطريق، وإيقاف المرور لهم.

const STEP := 1.0 / 20.0

var _network: RoadNetwork
var _traffic: TrafficSim
var _walkers: PedestrianSim


func before_each() -> void:
	_network = RoadNetwork.new()
	_network.build(ContentDB.get_doc("residential"), ContentDB.get_doc("road_pieces"))
	_traffic = TrafficSim.new()
	_traffic.setup(_network, ContentDB.get_records("traffic_vehicles"), 0, 0.0, 3)
	_walkers = PedestrianSim.new()
	_walkers.setup(_network, _traffic, 12, 3)


func _run(seconds: float, each_step: Callable = Callable()) -> void:
	for i in int(seconds / STEP):
		_walkers.step(STEP)
		_traffic.step(STEP)
		if each_step.is_valid():
			each_step.call()


## يضع ماشياً عند حافة خط العبور، مستعداً للنزول.
func _at_the_kerb(walker: PedestrianSim.Walker) -> void:
	var leg := walker.legs.find(PedestrianSim.ZEBRA)
	walker.index = leg
	walker.step_direction = 1
	walker.position = walker.points[leg]
	walker.frozen = 0.0


func _zebra_walker(quiet: bool) -> PedestrianSim.Walker:
	for walker in _walkers.walkers:
		if walker.ping_pong and walker.crossing.quiet_street == quiet:
			return walker
	return null


func test_walkers_are_spread_over_the_crossings() -> void:
	assert_eq(_walkers.walkers.size(), 12)
	var used := {}
	for walker in _walkers.walkers:
		used[walker.crossing.center] = true
		assert_eq(walker.legs.size(), walker.points.size() - (1 if walker.ping_pong else 0))
	assert_eq(used.size(), _network.crossings.size(), "every crossing has someone using it")


func test_walker_crosses_an_empty_road_and_is_reported_on_it() -> void:
	var walker := _zebra_walker(true)
	_at_the_kerb(walker)
	var start := walker.position
	# الدوال المجهولة تنسخ المتغيرات البسيطة، فتُجمع النتائج في قاموس.
	var seen := {"on_road": false, "reported": false}
	var check := func() -> void:
		if walker.on_road:
			seen.on_road = true
			if _traffic.pedestrians_on_road.has(walker.position):
				seen.reported = true
	_run(12.0, check)
	assert_true(seen.on_road, "walks across the road")
	assert_true(seen.reported, "traffic is told where the pedestrian is")
	assert_gt(walker.position.distance_to(start), float(walker.crossing.half), "gets to the other side")


func test_walker_waits_for_a_fast_car_then_crosses() -> void:
	var walker := _zebra_walker(false)
	_at_the_kerb(walker)
	var crossing := walker.crossing
	# عند الإشارة الضوئية لا ينزل الماشي إلا وإشارة السيارات حمراء: نبدأ من هناك.
	var lights: SignalController = (_network.tiles[crossing.cell].junction as RoadJunction).lights
	while lights != null and lights.state_for(str(crossing.arm)) != SignalController.State.RED:
		lights.advance(0.1)
	# سيارة اللاعب قادمة بسرعة نحو خط العبور.
	var toward: Vector2 = -(crossing.outward as Vector2)
	var car := {"position": (crossing.center as Vector2) + (crossing.outward as Vector2) * 18.0, "velocity": toward * 14.0, "radius": 2.2}
	_traffic.obstacles = [car]
	_run(0.5)
	assert_true(walker.waiting, "waits at the kerb")
	assert_false(walker.on_road)
	# السيارة توقفت بعيداً: يعبر.
	car.velocity = Vector2.ZERO
	_run(2.0)
	assert_false(walker.waiting)
	assert_true(walker.on_road)


func test_walker_does_not_step_out_beside_a_car_standing_on_the_crossing() -> void:
	var walker := _zebra_walker(true)
	_at_the_kerb(walker)
	_traffic.obstacles = [{"position": walker.crossing.center, "velocity": Vector2.ZERO, "radius": 2.2}]
	_run(2.0)
	assert_true(walker.waiting)


func test_passing_close_to_a_pedestrian_on_the_road_is_flagged() -> void:
	var walker := _zebra_walker(true)
	_at_the_kerb(walker)
	_run(2.5)
	assert_true(walker.on_road)
	watch_signals(_walkers)
	_traffic.obstacles = [{"position": walker.position + Vector2(1.5, 0), "velocity": Vector2(0, 6.0), "radius": 2.2}]
	_run(0.2)
	assert_signal_emit_count(_walkers, "endangered", 1)
	var held := walker.position
	_run(0.5)
	assert_eq(walker.position, held, "the pedestrian freezes for a moment")
	assert_signal_emit_count(_walkers, "endangered", 1, "one warning per incident")


func test_crossing_away_from_the_zebra_happens_only_on_quiet_streets_with_a_clear_road() -> void:
	var loopers := 0
	for walker in _walkers.walkers:
		if not walker.ping_pong:
			loopers += 1
			assert_true(walker.crossing.quiet_street, "nobody crosses the main street away from the zebra")
	assert_gt(loopers, 0)
	var walker: PedestrianSim.Walker
	for candidate in _walkers.walkers:
		if not candidate.ping_pong:
			walker = candidate
	var leg := walker.legs.find(PedestrianSim.JAYWALK)
	walker.index = leg
	walker.position = walker.points[leg]
	var crossing := walker.crossing
	var far_point := (walker.points[leg] + walker.points[leg + 1]) * 0.5
	_traffic.obstacles = [{"position": far_point + (crossing.outward as Vector2) * 25.0, "velocity": Vector2.ZERO, "radius": 2.2}]
	_run(1.0)
	assert_true(walker.waiting, "a car 25 m away is too close for crossing off the zebra")
	_traffic.obstacles = []
	_run(1.0)
	assert_false(walker.waiting)


func test_traffic_and_pedestrians_share_the_road_for_five_minutes() -> void:
	_traffic.target_count = 14
	_traffic.chaos = 0.25
	_traffic.populate()
	var was_on_road := {}
	var totals := {"crossed": 0, "closest": INF}
	var check := func() -> void:
		for walker in _walkers.walkers:
			if walker.on_road and not was_on_road.get(walker, false):
				totals.crossed += 1
			was_on_road[walker] = walker.on_road
			if walker.on_road:
				for agent in _traffic.agents:
					if agent.speed > 1.0:
						totals.closest = minf(totals.closest, agent.position().distance_to(walker.position))
	_run(300.0, check)
	gut.p("5 min: %d crossings, closest moving vehicle %.1f m, %d vehicles exited" % [totals.crossed, totals.closest, _traffic.exited])
	assert_gt(totals.crossed, 20, "pedestrians keep crossing")
	assert_gt(totals.closest, 2.0, "no moving vehicle comes within two metres of a pedestrian on the road")
	assert_eq(_traffic.gridlock_removals, 0)
	assert_gt(_traffic.exited, 20, "traffic still flows with pedestrians about")


func test_a_walker_waits_rather_than_walk_into_a_standing_car() -> void:
	var network := RoadNetwork.new()
	network.build(ContentDB.get_doc("residential"), ContentDB.get_doc("road_pieces"))
	var traffic := TrafficSim.new()
	traffic.setup(network, ContentDB.get_records("traffic_vehicles"), 0, 0.0, 3)
	var sim := PedestrianSim.new()
	sim.setup(network, traffic, 4, 5)
	var walker := sim.walkers[0]
	var start := walker.position
	var target := walker.points[walker.target_index()]
	var along := (target - start).normalized()
	# سيارة واقفة على الرصيف أمامه بمترين.
	traffic.obstacles = [{"position": start + along * 2.2, "velocity": Vector2.ZERO, "radius": 2.3}]
	for i in 120:
		sim.step(1.0 / 30.0)
	assert_lt(walker.position.distance_to(start), 0.6, "he stops short of the car")
	assert_true(walker.waiting)
	traffic.obstacles = []
	for i in 60:
		sim.step(1.0 / 30.0)
	assert_gt(walker.position.distance_to(start), 1.5, "and walks on when it has gone")


## عند الإشارة الضوئية ينتظر الماشي حتى تحمرّ إشارة الشارع الذي يقطعه: لا يخرج أمام سائق إشارته خضراء.
func test_walker_at_a_signal_waits_for_the_cars_to_have_red() -> void:
	var walker: PedestrianSim.Walker
	for candidate in _walkers.walkers:
		var tile: Dictionary = _network.tiles[candidate.crossing.cell]
		if (tile.junction as RoadJunction).lights != null and candidate.crossing.arm == "w" and candidate.ping_pong:
			walker = candidate
	assert_not_null(walker, "someone uses the crossing over the main street at the lights")
	var lights: SignalController = (_network.tiles[walker.crossing.cell].junction as RoadJunction).lights
	assert_eq(lights.state_for("w"), SignalController.State.GREEN, "the main street starts on green")
	_at_the_kerb(walker)
	var seen := {"stepped_out_on_green": false, "crossed": false}
	var check := func() -> void:
		if walker.on_road and lights.state_for("w") == SignalController.State.GREEN and not seen.crossed:
			seen.stepped_out_on_green = true
		if walker.on_road:
			seen.crossed = true
	_run(8.0, check)
	assert_false(seen.crossed, "cars have green: the walker stays on the kerb")
	_run(60.0, check)
	assert_true(seen.crossed, "he crosses once the cars have red")
	assert_false(seen.stepped_out_on_green)


# --- المشاة وأجسام المركبات ------------------------------------------------------

func _body(at: Vector2, heading: Vector2, speed: float = 0.0, player: bool = false) -> Dictionary:
	return {"position": at, "heading": heading, "half": Vector2(0.9, 2.2), "speed": speed,
		"velocity": heading * speed, "player": player}


## صاحب المشروع: «الناس يمرّون من خلال السيارات».
func test_a_walker_never_walks_through_a_standing_car() -> void:
	var walker := _zebra_walker(true)
	_at_the_kerb(walker)
	var target: Vector2 = walker.points[walker.target_index()]
	var along := (target - walker.position).normalized()
	# سيارة واقفة على خط العبور نفسه، بعرض الطريق.
	var car := _body(walker.position + along * 3.0, Vector2(-along.y, along.x))
	var closest := INF
	var deepest := -INF
	for i in int(40.0 / STEP):
		_walkers.bodies = [car]
		_walkers.step(STEP)
		_traffic.step(STEP)
		var offset: Vector2 = walker.position - (car.position as Vector2)
		var inside := minf(0.9 - absf(offset.dot(along)), 2.2 - absf(offset.dot(car.heading)))
		deepest = maxf(deepest, inside)
		closest = minf(closest, walker.position.distance_to(target))
	assert_lt(deepest, 0.0, "he was never inside the car's body")
	assert_lt(closest, 1.0, "and he still got to the other side, round its end")


func test_a_walker_struck_by_the_moving_player_falls_and_stays_down() -> void:
	var walker := _zebra_walker(true)
	_at_the_kerb(walker)
	watch_signals(_walkers)
	var heading := Vector2(1, 0)
	_walkers.bodies = [_body(walker.position - heading * 1.0, heading, 6.0, true)]
	_walkers.step(STEP)
	assert_true(walker.down, "the car reached him at speed")
	assert_signal_emitted(_walkers, "struck")
	assert_almost_eq(walker.fell_toward.dot(heading), 1.0, 0.01, "he falls the way he was pushed")
	var where := walker.position
	_walkers.bodies = []
	_run(5.0)
	assert_eq(walker.position, where, "he does not get up and walk on")
	assert_has(_traffic.pedestrians_on_road, where, "traffic still stops short of him")
	walker.gone = true
	_run(0.5)
	assert_does_not_have(_traffic.pedestrians_on_road, where, "once the ambulance has taken him the road is clear")


func test_the_car_never_ends_up_on_top_of_the_one_it_struck() -> void:
	var walker := _zebra_walker(true)
	_at_the_kerb(walker)
	var heading := Vector2(1, 0)
	var car := walker.position - heading * 1.0
	_walkers.bodies = [_body(car, heading, 8.0, true)]
	_walkers.step(STEP)
	assert_true(walker.down)
	var struck_at := walker.position
	# السيارة تكمل اثني عشر متراً بعد الصدمة (سائق لم يكبح).
	for i in 120:
		car += heading * 0.1
		_walkers.bodies = [_body(car, heading, 6.0, true)]
		_walkers.step(STEP)
		assert_false(PedestrianSim._inside(_walkers.bodies[0], walker.position, -0.3), "never underneath the car")
	assert_lt(walker.position.distance_to(struck_at), PedestrianSim.CARRY_MAX_M + 3.5, "pushed a little, then left beside the car: not dragged down the road")
	var where := walker.position
	_walkers.bodies = [_body(car, heading, 0.0, true)]
	_run(1.0)
	assert_eq(walker.position, where, "and rests there once the car has stopped")


func test_reversing_over_the_one_it_struck_is_not_possible_either() -> void:
	var walker := _zebra_walker(true)
	_at_the_kerb(walker)
	var heading := Vector2(1, 0)
	# السيارة ترجع إلى الخلف نحوه: مؤخرتها تبلغه.
	var car := walker.position + heading * 2.3
	var body := _body(car, heading, 3.0, true)
	body.velocity = -heading * 3.0
	_walkers.bodies = [body]
	_walkers.step(STEP)
	assert_true(walker.down, "struck by the rear")
	for i in 80:
		car -= heading * 0.05
		body = _body(car, heading, 3.0, true)
		body.velocity = -heading * 3.0
		_walkers.bodies = [body]
		_walkers.step(STEP)
		assert_false(PedestrianSim._inside(body, walker.position, -0.3), "never underneath the reversing car")


## من حرّر الفرامل وزحف نحو ماشٍ: الماشي يتنحّى، ولا تمرّ السيارة من خلاله، ولا يُحسب صدماً.
func test_a_creeping_car_makes_the_walker_step_aside_and_never_passes_through_him() -> void:
	var walker := _zebra_walker(true)
	_at_the_kerb(walker)
	watch_signals(_walkers)
	var heading := Vector2(1, 0)
	var car := walker.position - heading * 3.2
	for i in 120:
		car += heading * 1.5 * STEP
		_walkers.bodies = [_body(car, heading, 1.5, true)]
		_walkers.step(STEP)
		assert_false(PedestrianSim._inside(_walkers.bodies[0], walker.position, 0.0), "the car does not pass through him")
	assert_false(walker.down, "creep speed does not knock anyone down")
	assert_signal_not_emitted(_walkers, "struck")


func test_a_new_drive_puts_fallen_walkers_back_on_their_feet() -> void:
	var walker := _zebra_walker(true)
	_at_the_kerb(walker)
	var heading := Vector2(1, 0)
	_walkers.bodies = [_body(walker.position - heading * 1.0, heading, 6.0, true)]
	_walkers.step(STEP)
	assert_true(walker.down)
	walker.gone = true
	_walkers.bodies = []
	_walkers.revive_all()
	assert_false(walker.down)
	assert_false(walker.gone)
	var where := walker.position
	_run(4.0)
	assert_ne(walker.position, where, "he walks on")


func test_a_car_inching_forward_does_not_knock_a_walker_down() -> void:
	var walker := _zebra_walker(true)
	_at_the_kerb(walker)
	var heading := Vector2(1, 0)
	_walkers.bodies = [_body(walker.position - heading * 1.0, heading, 0.8, true)]
	_walkers.step(STEP)
	assert_false(walker.down, "at a crawl he steps aside; it is not a collision")


func test_few_walkers_are_spread_over_the_whole_city() -> void:
	# «منخفضة»: 20 ماشياً وخطوط عبور المدينة بأوزانها أكثر من ذلك. كانوا يأخذون أول الخانات (الشمال) وحدها.
	var network := RoadNetwork.new()
	network.build(ContentDB.get_doc("city"), ContentDB.get_doc("road_pieces"))
	var traffic := TrafficSim.new()
	traffic.setup(network, ContentDB.get_records("traffic_vehicles"), 0, 0.0, 3)
	var walkers := PedestrianSim.new()
	walkers.setup(network, traffic, 20, 3)
	var south := 0
	var north := 0
	for walker in walkers.walkers:
		if (walker.crossing.center as Vector2).y < 0.0:
			south += 1
		else:
			north += 1
	assert_gt(south, 5, "the souq and the university (south) have people too")
	assert_gt(north, 5)
	# الخانات موزّعة بالتساوي وتبقى ضمن التوزيع، وما زاد عن التوزيع يدور عليه كما كان.
	assert_eq(PedestrianSim.pool_slot(0, 20, 45), 0)
	assert_eq(PedestrianSim.pool_slot(19, 20, 45), 42)
	assert_eq(PedestrianSim.pool_slot(10, 20, 45), 22)
	assert_eq(PedestrianSim.pool_slot(50, 60, 45), 5)
	assert_eq(PedestrianSim.pool_slot(3, 6, 45, true), 3, "near a focus the nearest crossings come first")
