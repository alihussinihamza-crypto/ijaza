extends GutTest
## صاحب المشروع: «دخول شخص بشخص أثناء المسير ودخول الأشخاص في الأشياء».
## يبني كل خريطة طرق بمرورها ومشاتها ويشغّلها دقائق، ويعدّ:
## (أ) شخصين يتداخل جسماهما، (ب) شخصاً داخل جدار أو عمود أو شاخصة أو شجرة أو حاوية أو سيارة واقفة،
## (ج) شخصاً داخل مركبة مرور، و(د) قدماً تنزلق (سرعة الحركة المرسومة غير سرعة المشي) ودوراناً مفاجئاً.

const STEP := 1.0 / 30.0
const SECONDS := 300.0
## مسافة بين مركزي شخصين دونها يتداخل الجسمان (كتفان بعرض نحو 0.5 م).
const PERSON_GAP := 0.55
## نصف جسم الماشي: مركزه أقرب من هذا إلى عائق يعني أن جسمه داخله.
const BODY_RADIUS := 0.2
## أسرع دوران معقول للجسم (راديان/ثانية): أسرع منه قفزة.
const TURN_LIMIT := 7.0
## فرق بين سرعة الحركة المرسومة وسرعة المشي الفعلية يُرى انزلاقاً للقدم.
const SLIDE_LIMIT := 0.35


func _build(map_id: String, backdrop: bool = false) -> RoadMap:
	var map := RoadMap.new()
	map.backdrop = backdrop
	map.set_physics_process(false)
	add_child_autofree(map)
	map.setup(ContentDB.get_doc(map_id))
	# المحاكاة يتقدم بها الاختبار نفسه، لا خطوة الفيزياء.
	map.set_physics_process(false)
	map.traffic.populate()
	return map


## سرعة حركة المشي كما يرسمها PedestrianView لهذا الماشي الآن.
func _shown_pace(walker: PedestrianSim.Walker) -> float:
	return walker.pace


func _facing(walker: PedestrianSim.Walker) -> Vector2:
	return walker.facing


## سيارة لاعب متعثّر: تزحف إلى خط عبور بعد آخر وتقف عليه (وأحياناً صعدت نصفها على الرصيف)، ثم تزحف عبره.
## المشاة يدورون حولها أو يتنحّون عنها: يجب ألا يدفعهم ذلك إلى جدار أو عمود أو شخص آخر.
func _clumsy_player(map: RoadMap, time: float) -> Dictionary:
	var crossings := map.network.crossings
	var turn := int(time / 15.0)
	var crossing: Dictionary = crossings[(turn * 3) % crossings.size()]
	var across: Vector2 = crossing.across
	var outward: Vector2 = crossing.outward
	var lateral: float = float(crossing.half) - 1.0 if turn % 2 == 0 else float(crossing.half) + 0.4
	# تقترب زاحفةً ستة أمتار، تقف على الخط ست ثوانٍ، ثم تزحف عبره.
	var into := fmod(time, 15.0)
	var heading := -outward
	var travelled := minf(into, 4.0) * 1.5 + maxf(into - 10.0, 0.0) * 1.0
	var at: Vector2 = (crossing.center as Vector2) + across * lateral + outward * 7.0 + heading * travelled
	var speed := 1.5 if into < 4.0 else (1.0 if into > 10.0 else 0.0)
	return {"position": at, "heading": heading, "half": Vector2(0.9, 2.2), "speed": speed,
		"velocity": heading * speed, "player": true}


## things: سجل العوائق الذي يُقاس عليه (سجل الخريطة نفسها إن لم يُعطَ).
func _measure(map: RoadMap, clumsy: bool = false, things: WalkObstacles = null) -> Dictionary:
	if things == null:
		things = map.walk_obstacles
	var sim := map.walkers
	var walkers := sim.walkers
	var counts := {"person_overlaps": 0, "person_overlap_s": 0.0, "closest_pair": INF,
		"inside_things": 0, "inside_things_s": 0.0, "things": {}, "clearance": {},
		"inside_traffic": 0, "inside_traffic_s": 0.0,
		"slides_s": 0.0, "snaps": 0, "walked": 0.0, "crossings": 0, "longest_stand_s": 0.0}
	var standing := {}
	var pairs := {}
	var in_thing := {}
	var in_car := {}
	var was_on_road := {}
	var last_position := {}
	var last_facing := {}
	for walker in walkers:
		last_position[walker] = walker.position
		last_facing[walker] = _facing(walker)
	for i in int(SECONDS / STEP):
		sim.bodies = map._vehicle_bodies()
		if clumsy:
			sim.bodies.append(_clumsy_player(map, i * STEP))
		sim.step(STEP)
		map.traffic.step(STEP)
		for a in walkers.size():
			var walker := walkers[a]
			if walker.down or walker.gone:
				continue
			var moved: float = walker.position.distance_to(last_position[walker])
			counts.walked += moved
			standing[walker] = 0.0 if moved > 0.001 else float(standing.get(walker, 0.0)) + STEP
			if standing[walker] > counts.longest_stand_s:
				counts.longest_stand_s = standing[walker]
				counts.stander = walker
			if absf(moved / STEP - _shown_pace(walker)) > SLIDE_LIMIT:
				counts.slides_s += STEP
			var turned := absf((last_facing[walker] as Vector2).angle_to(_facing(walker)))
			if turned / STEP > TURN_LIMIT:
				counts.snaps += 1
			last_position[walker] = walker.position
			last_facing[walker] = _facing(walker)
			if walker.on_road and not was_on_road.get(walker, false):
				counts.crossings += 1
			was_on_road[walker] = walker.on_road
			for b in range(a + 1, walkers.size()):
				var other := walkers[b]
				if other.down or other.gone:
					continue
				var gap := walker.position.distance_to(other.position)
				counts.closest_pair = minf(counts.closest_pair, gap)
				var key := a * 1000 + b
				var touching := gap < PERSON_GAP
				if touching:
					counts.person_overlap_s += STEP
					if not pairs.get(key, false):
						counts.person_overlaps += 1
				pairs[key] = touching
			var thing := things.hit(walker.position, BODY_RADIUS)
			if not thing.is_empty():
				counts.inside_things_s += STEP
				if not in_thing.get(walker, false):
					counts.inside_things += 1
					counts.things[thing.label] = int(counts.things.get(thing.label, 0)) + 1
			in_thing[walker] = not thing.is_empty()
			for box: Dictionary in things.near(walker.position, 1.0):
				var clear := 1.0 - WalkObstacles.push_out(box, walker.position, 1.0).length()
				if clear < float(counts.clearance.get(box.label, INF)):
					counts.clearance[box.label] = snappedf(clear, 0.01)
			var in_vehicle := false
			for body: Dictionary in sim.bodies:
				if (body.position as Vector2).distance_to(walker.position) < 4.0:
					var clear := 1.0 - WalkObstacles.push_out(body, walker.position, 1.0).length()
					counts.clearance["vehicle"] = minf(float(counts.clearance.get("vehicle", INF)), snappedf(clear, 0.01))
				# السيارات الواقفة عوائق ثابتة (تُعدّ في السجل). وسيارة اللاعب المتعثّرة تُعدّ بعد ثانية من وصولها.
				if not map._parked_bodies.has(body):
					if PedestrianSim._inside(body, walker.position, BODY_RADIUS - 0.1):
						in_vehicle = true
						break
			if in_vehicle:
				counts.inside_traffic_s += STEP
				if not in_car.get(walker, false):
					counts.inside_traffic += 1
			in_car[walker] = in_vehicle
	return counts


func _report(map_id: String, map: RoadMap, counts: Dictionary) -> void:
	gut.p("%s, %d people, %d obstacles, %.0f s: person overlaps %d (%.1f s, closest %.2f m), inside things %d (%.1f s) %s, nearest things %s, inside traffic %d (%.1f s), sliding feet %.1f s, snap turns %d, walked %.0f m, crossings %d, longest stand %.0f s" % [
		map_id, map.walkers.walkers.size(), map.walk_obstacles.size(), SECONDS,
		counts.person_overlaps, counts.person_overlap_s, counts.closest_pair,
		counts.inside_things, counts.inside_things_s, counts.things, counts.clearance,
		counts.inside_traffic, counts.inside_traffic_s, counts.slides_s, counts.snaps, counts.walked, counts.crossings, counts.longest_stand_s])


func _check(map_id: String, clumsy: bool = false, backdrop: bool = false) -> void:
	var map := _build(map_id, backdrop)
	# المشهد الخفيف يُقاس على سجل الخريطة الكاملة: سجله الفارغ (قبل القرار 258) لم يكن يرى جداراً يُدخل فيه.
	var counts := _measure(map, clumsy, _build(map_id).walk_obstacles if backdrop else null)
	_report(map_id + (" with a car stopped on the crossings" if clumsy else "") + (" behind the menu" if backdrop else ""), map, counts)
	if counts.longest_stand_s > 60.0:
		var who: PedestrianSim.Walker = counts.stander
		gut.p("stood longest: at %s leg %s index %d dir %d waiting %s frozen %.1f lane %.2f goal %.2f started %s points %s" % [
			who.position, who.current_leg(), who.index, who.step_direction, who.waiting, who.frozen, who.lane, who.lane_goal, who.started, who.points])
		for other in map.walkers.walkers:
			if other != who and other.position.distance_to(who.position) < 3.0:
				gut.p("  near: %s waiting %s leg %s" % [other.position, other.waiting, other.current_leg()])
		for box: Dictionary in map.walk_obstacles.near(who.position, 1.5):
			gut.p("  thing: %s at %s half %s" % [box.label, box.position, box.half])
	var people := map.walkers.walkers.size()
	assert_eq(counts.person_overlaps, 0, "nobody walks into anybody")
	assert_eq(counts.inside_things, 0, "nobody walks into a wall, post, sign, tree or bin")
	assert_eq(counts.inside_traffic, 0, "nobody is inside a moving vehicle")
	assert_lt(counts.slides_s, SECONDS * people * 0.01, "the feet keep to the ground")
	assert_eq(counts.snaps, 0, "nobody spins round on the spot")
	# بلا هذا يُصلَح التداخل بإيقاف الناس: يجب أن يبقوا يمشون ويعبرون.
	assert_gt(counts.walked / people, SECONDS * 0.6, "people keep walking")
	assert_gt(counts.crossings, people * 2, "and keep crossing the street")
	# أطول وقوف: انتظار إشارة حمراء أو سيارة على خط العبور، لا عالق إلى الأبد.
	assert_lt(counts.longest_stand_s, 90.0, "nobody is stuck for good")


func test_people_in_the_residential_quarter_keep_apart_and_out_of_things() -> void:
	_check("residential")


func test_people_in_the_city_centre_keep_apart_and_out_of_things() -> void:
	_check("downtown")


func test_people_in_the_city_keep_apart_and_out_of_things() -> void:
	_check("city")


## المشهد الخفيف خلف القائمة (القرار 231) كان بلا سجل عوائق، فمشى مشاته في الجدران (القرار 258).
func test_people_behind_the_menu_keep_apart_and_out_of_things() -> void:
	_check(MenuBackdrop.MAP_ID, false, true)


func test_a_car_standing_on_the_crossings_does_not_push_people_into_things() -> void:
	_check("residential", true)


func test_the_highway_and_the_yard_have_nobody_on_foot() -> void:
	var map := _build("highway")
	assert_eq(map.walkers.walkers.size(), 0, "no pedestrians beside the highway")
	assert_false(ContentDB.get_doc("training_yard").has("traffic"), "the yard has no traffic and no pedestrians")


## السجل يعرف العوائق المعروفة: كل شاخصة وعمود إشارة وجدار.
func test_the_obstacle_registry_knows_what_stands_on_the_pavement() -> void:
	var map := _build("residential")
	var labels := {}
	for box: Dictionary in map.walk_obstacles.boxes:
		labels[box.label] = int(labels.get(box.label, 0)) + 1
	gut.p("residential obstacles: %s" % [labels])
	assert_gt(int(labels.get("sign", 0)), 10)
	assert_gt(int(labels.get("signal_pole", 0)), 3)
	assert_gt(int(labels.get("street_lamp", 0)), 10)
	assert_gt(int(labels.get("solid", 0)), 50)
	for foot: Vector3 in map._posts.feet:
		assert_true(map.walk_obstacles.blocks(Vector2(foot.x, foot.z), 0.0), "every sign post is known")
