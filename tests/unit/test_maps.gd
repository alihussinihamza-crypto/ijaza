extends GutTest
## خرائط الطرق كلها: الشبكة تُبنى بلا خطأ، والمرور يجري فيها دقائق بلا تعلّق ولا تداخل.

const STEP := 1.0 / 20.0
const MAPS: PackedStringArray = ["residential", "downtown", "highway", "najaf"]


func _network(map_id: String) -> RoadNetwork:
	var network := RoadNetwork.new()
	network.build(ContentDB.get_doc(map_id), ContentDB.get_doc("road_pieces"))
	return network


func test_every_map_builds_a_sound_network() -> void:
	for map_id in MAPS:
		var layout := ContentDB.get_doc(map_id)
		assert_false(layout.is_empty(), map_id + " is registered in ContentDB")
		var network := _network(map_id)
		assert_eq(Array(network.errors), [], map_id)
		assert_gt(network.entries.size(), 0, map_id + " has ways in for traffic")
		assert_gt(network.exits.size(), 0, map_id + " has ways out")
		for segment in network.segments:
			if not segment.is_exit:
				assert_gt(segment.next.size(), 0, "%s: lane %d leads somewhere" % [map_id, segment.id])
		var spawn: Dictionary = layout.spawn
		var tile: Dictionary = network.tiles.get(Vector2i(spawn.cell[0], spawn.cell[1]), {})
		assert_true(tile.get("arms", {}).has(spawn.arm), map_id + ": the player starts on a road")


func test_every_map_has_a_menu_entry_a_name_and_a_budget() -> void:
	var budgets: Dictionary = ContentDB.get_doc("perf_budget").get("scenes", {})
	for map_id in MAPS:
		assert_ne(ContentDB.localized(ContentDB.get_doc(map_id).get("name", "")), "", map_id)
		assert_true(budgets.has(map_id), map_id)
		assert_ne(tr("MENU_START_" + map_id.to_upper()), "MENU_START_" + map_id.to_upper())


func test_posted_limits_have_a_sign_to_show_them() -> void:
	for id: String in ContentDB.get_doc("road_pieces").profiles:
		var limit := int(ContentDB.get_doc("road_pieces").profiles[id].speed_limit_kmh)
		assert_true(SignPosts.has("speed_limit_%d" % limit), "a sign for the %d limit of %s" % [limit, id])


func test_five_minutes_of_traffic_flow_on_every_new_map() -> void:
	for map_id: String in ["downtown", "highway", "najaf"]:
		var layout := ContentDB.get_doc(map_id)
		var network := _network(map_id)
		var sim := TrafficSim.new()
		sim.setup(network, ContentDB.get_records("traffic_vehicles"), int(layout.traffic.vehicles), float(layout.traffic.chaos), 11)
		sim.populate()
		var worst := {"stationary": 0.0, "overlap": 0.0, "conflicts": 0, "moving": 0, "samples": 0, "fastest": 0.0}
		for i in int(300.0 / STEP):
			sim.step(STEP)
			for agent in sim.agents:
				worst.stationary = maxf(worst.stationary, agent.stationary_time)
				worst.fastest = maxf(worst.fastest, agent.speed)
				worst.samples += 1
				if agent.speed > 1.0:
					worst.moving += 1
			for segment in network.segments:
				for a in segment.vehicles.size():
					for b in range(a + 1, segment.vehicles.size()):
						var first: TrafficAgent = segment.vehicles[a]
						var second: TrafficAgent = segment.vehicles[b]
						worst.overlap = maxf(worst.overlap, (first.length + second.length) * 0.5 - absf(first.s - second.s))
				if segment.kind == LaneSegment.Kind.CONNECTOR and not segment.vehicles.is_empty():
					for conflict in segment.conflicts:
						if not conflict.vehicles.is_empty():
							worst.conflicts += 1
		gut.p("%s, 5 min: spawned %d, exited %d, on the map %d, longest stop %.0f s, moving %.0f%%, fastest %.0f km/h" % [
			map_id, sim.spawned, sim.exited, sim.agents.size(), worst.stationary,
			100.0 * worst.moving / maxf(worst.samples, 1), worst.fastest * 3.6])
		assert_eq(sim.gridlock_removals, 0, map_id + ": no vehicle had to be removed for being stuck")
		assert_lt(worst.stationary, 90.0, map_id)
		assert_lt(worst.overlap, 0.3, map_id + ": vehicles never overlap on a lane")
		assert_eq(worst.conflicts, 0, map_id + ": never two vehicles on crossing paths in a junction")
		assert_gt(sim.exited, 10, map_id + ": traffic flows through")
		assert_gt(float(worst.moving) / worst.samples, 0.5, map_id)


func test_traffic_slows_to_a_crawl_through_the_checkpoint() -> void:
	var network := _network("highway")
	assert_eq(network.checkpoints.size(), 1)
	var sim := TrafficSim.new()
	sim.setup(network, ContentDB.get_records("traffic_vehicles"), 16, 0.0, 5)
	sim.populate()
	var fastest_inside := 0.0
	var passes := 0
	for i in int(240.0 / STEP):
		sim.step(STEP)
		for agent in sim.agents:
			if agent.segment.checkpoint and agent.s > 4.0 and agent.s < agent.segment.length - 4.0:
				fastest_inside = maxf(fastest_inside, agent.speed)
				passes += 1
	assert_gt(passes, 50, "vehicles do pass through it")
	assert_lt(fastest_inside * 3.6, RoadNetwork.CHECKPOINT_SPEED_KMH + 6.0, "and none rushes through")


# --- السيطرة والطقس في محرك القواعد ---------------------------------------------

const KMH := 1.0 / 3.6


## لقطة لسيارة على الطريق السريع متجهة شرقاً، على بعد ahead متراً قبل مركز السيطرة (سالب: بعدها).
func _near_checkpoint(network: RoadNetwork, ahead: float, speed_kmh: float) -> DrivingObservation:
	var checkpoint: Dictionary = network.checkpoints[0]
	var heading := Vector2(-1, 0)
	var o := DrivingObservation.new()
	o.network = network
	o.heading = heading
	o.position = (checkpoint.center as Vector2) - heading * ahead + Vector2(0, -6.75)
	o.velocity = heading * speed_kmh * KMH
	var found := network.locate(o.position)
	if not found.is_empty():
		o.lane = found.segment
		o.lane_s = found.s
		o.lane_lateral = found.lateral
	return o


func _drive_through(engine: RuleEngine, network: RoadNetwork, speed_kmh: float, tweak: Callable = Callable()) -> void:
	var ahead := 170.0
	var time := 0.0
	while ahead > -40.0:
		var o := _near_checkpoint(network, ahead, speed_kmh)
		o.time = time
		o.delta = 1.0 / 30.0
		if tweak.is_valid():
			tweak.call(o)
		engine.observe(o)
		ahead -= speed_kmh * KMH / 30.0
		time += 1.0 / 30.0


func test_instructor_warns_before_the_checkpoint_and_remarks_on_rushing_it() -> void:
	var network := _network("highway")
	var engine := RuleEngine.new(ContentDB.get_doc("rules"))
	_drive_through(engine, network, 90.0)
	assert_has(engine.hints, "checkpoint_ahead", "told in time to slow down")
	assert_has(engine.notes, "checkpoint_too_fast")
	assert_eq(engine.checkpoints_passed, 0)
	assert_eq(engine.detected, [] as Array[String], "a remark, not a fine: we hold no legal text on checkpoints")


func test_walking_pace_through_the_checkpoint_counts_as_a_good_pass() -> void:
	var network := _network("highway")
	var engine := RuleEngine.new(ContentDB.get_doc("rules"))
	_drive_through(engine, network, 18.0)
	assert_eq(engine.notes, [] as Array[String])
	assert_does_not_have(engine.hints, "checkpoint_ahead", "already slow: nothing to say")
	assert_eq(engine.checkpoints_passed, 1)
	_drive_through(engine, network, 18.0, func(o: DrivingObservation) -> void:
		o.night = true
		o.high_beam = true)
	assert_has(engine.notes, "checkpoint_high_beam")
	assert_eq(engine.checkpoints_passed, 1, "main beam into the checkpoint at night is not a good pass")


func test_poor_visibility_asks_for_lights_and_rain_for_wipers() -> void:
	var network := _network("highway")
	var engine := RuleEngine.new(ContentDB.get_doc("rules"))
	var time := 0.0
	for phase: Array in [[false, false, true, true, []], [true, false, false, true, ["no_lights_poor_visibility"]],
			[true, true, true, false, ["no_lights_poor_visibility", "wipers_off_in_rain"]]]:
		for i in 30 * 7:
			var o := _near_checkpoint(network, 400.0, 60.0)
			o.time = time
			o.delta = 1.0 / 30.0
			o.low_visibility = phase[0]
			o.raining = phase[1]
			o.lights_on = phase[2]
			o.wipers_on = phase[3]
			engine.observe(o)
			time += 1.0 / 30.0
		assert_eq(Array(engine.notes), phase[4])


func test_weather_changes_the_look_and_rain_wets_the_road() -> void:
	var doc := ContentDB.get_doc("atmosphere")
	for id: String in doc.weather_order:
		assert_true(doc.weather.has(id), id)
		assert_ne(tr(str(doc.weather[id].label_key)), str(doc.weather[id].label_key), id + " has a name on the pause menu")
	var air := Atmosphere.new()
	add_child_autofree(air)
	air.apply("noon", "clear")
	var clear_fog := air.environment.fog_density
	assert_false(air.is_raining())
	assert_false(air.low_visibility())
	air.apply("noon", "rain")
	assert_true(air.is_raining())
	assert_true(air.low_visibility())
	assert_eq(air.weather_surface(), "wet_asphalt")
	assert_true(ContentDB.get_doc("physics").surfaces.has(air.weather_surface()))
	air.apply("noon", "fog")
	assert_gt(air.environment.fog_density, clear_fog * 4.0)
	air.apply("night", "clear")
	assert_true(air.low_visibility(), "night is poor visibility too")
	air.apply("noon", "no such weather")
	assert_eq(air.weather_id, "clear")
