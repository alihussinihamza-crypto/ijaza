extends GutTest
## خرائط الطرق كلها: الشبكة تُبنى بلا خطأ، والمرور يجري فيها دقائق بلا تعلّق ولا تداخل.

const STEP := 1.0 / 20.0
const MAPS: PackedStringArray = ["residential", "downtown", "highway"]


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
	for map_id: String in ["downtown", "highway"]:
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
