extends GutTest
## شبكة الطرق: بناء المسارات من القطع، الربط بين القطع، التعارضات، والإشارة الضوئية.

const Kind := LaneSegment.Kind
const Turn := LaneSegment.Turn

var _network: RoadNetwork


func before_all() -> void:
	_network = RoadNetwork.new()
	_network.build(ContentDB.get_doc("residential"), ContentDB.get_doc("road_pieces"))


func _tile(row: int, col: int) -> Dictionary:
	return _network.tiles[Vector2i(row, col)]


func _connector(row: int, col: int, from_arm: String, to_arm: String, lane: int = 0) -> LaneSegment:
	for connector: LaneSegment in (_tile(row, col).junction as RoadJunction).connectors:
		if connector.arm == from_arm and connector.lane_index == lane and connector.next[0].arm == to_arm:
			return connector
	return null


func test_residential_map_builds_without_errors() -> void:
	assert_eq(Array(_network.errors), [])
	assert_eq(_network.rows, 4)
	assert_eq(_network.cols, 7)
	assert_eq(_network.entries.size(), 5, "two main lanes at each end and one residential lane in the south")
	assert_eq(_network.exits.size(), 5)


func test_every_lane_leads_somewhere_and_every_exit_can_be_reached() -> void:
	for segment in _network.segments:
		if segment.is_exit:
			continue
		assert_gt(segment.next.size(), 0, "segment %d (%s arm %s) has a way on" % [segment.id, segment.kind, segment.arm])
	# لا تغيير مسارات بعد، فليس كل مخرج متاحاً من كل مدخل. المطلوب: من كل مدخل أكثر من مخرج، وكل مخرج له مدخل.
	var reachable_from_somewhere := {}
	for entry in _network.entries:
		var seen := {}
		var queue: Array[LaneSegment] = [entry]
		var reached := {}
		while not queue.is_empty():
			var segment: LaneSegment = queue.pop_back()
			if seen.has(segment.id):
				continue
			seen[segment.id] = true
			if segment.is_exit:
				reached[segment.id] = true
				reachable_from_somewhere[segment.id] = true
			queue.append_array(segment.next)
		assert_gte(reached.size(), 2, "entry %d leads to more than one exit" % entry.id)
	assert_eq(reachable_from_somewhere.size(), _network.exits.size(), "every exit can be reached")


func test_traffic_keeps_to_the_right() -> void:
	# الذراع الشمالية: الداخل يتجه جنوباً ويمينه الغرب (+X).
	var arm: Dictionary = _tile(1, 1).arms["n"]
	var lane_in: LaneSegment = arm["in"][0]
	var lane_out: LaneSegment = arm["out"][0]
	var center: Vector2 = _tile(1, 1).center
	assert_almost_eq(lane_in.direction_at(1.0), Vector2(0, -1), Vector2(0.001, 0.001), "the in lane heads south")
	assert_gt(lane_in.points[0].x, center.x, "southbound traffic is on the west side")
	assert_lt(lane_out.points[0].x, center.x, "northbound traffic is on the east side")
	assert_eq(RoadNetwork.right_of(Vector2(0, 1)), Vector2(-1, 0), "facing north, right is east")


func test_lanes_join_end_to_start_across_tiles() -> void:
	for segment in _network.segments:
		for following in segment.next:
			assert_almost_eq(segment.points[segment.points.size() - 1].distance_to(following.points[0]), 0.0, 0.01,
				"segment %d meets segment %d" % [segment.id, following.id])


func test_turns_at_the_signalled_crossing() -> void:
	# من الغرب على الشارع الرئيسي: المسار الأيسر مستقيم ويسار، والأيمن مستقيم ويمين.
	var inner: LaneSegment = _tile(2, 3).arms["w"]["in"][0]
	var outer: LaneSegment = _tile(2, 3).arms["w"]["in"][1]
	var inner_turns: Array = inner.next.map(func(c: LaneSegment) -> int: return c.turn)
	var outer_turns: Array = outer.next.map(func(c: LaneSegment) -> int: return c.turn)
	inner_turns.sort()
	outer_turns.sort()
	assert_eq(inner_turns, [Turn.STRAIGHT, Turn.LEFT])
	assert_eq(outer_turns, [Turn.STRAIGHT, Turn.RIGHT])
	# من الغرب نحو الشرق: الشمال على اليسار والجنوب على اليمين.
	assert_eq(_connector(2, 3, "w", "n").turn, Turn.LEFT)
	assert_eq(_connector(2, 3, "w", "s", 1).turn, Turn.RIGHT)


func test_left_turn_conflicts_with_oncoming_traffic_but_opposite_straights_do_not() -> void:
	var left := _connector(2, 3, "w", "n")
	var oncoming := _connector(2, 3, "e", "w", 0)
	var same_way := _connector(2, 3, "w", "e", 0)
	assert_true(left.conflicts.has(oncoming), "turning left crosses oncoming traffic")
	assert_false(same_way.conflicts.has(oncoming), "opposite straights pass side by side")
	var cross := _connector(2, 3, "n", "s")
	assert_true(same_way.conflicts.has(cross), "the side street crosses the main street")
	for connector: LaneSegment in (_tile(2, 3).junction as RoadJunction).connectors:
		for other in connector.conflicts:
			assert_true(other.conflicts.has(connector), "conflicts are mutual")
			assert_ne(other.previous, connector.previous, "lanes that start together do not conflict")


func test_a_plain_bend_has_no_conflicts() -> void:
	for connector: LaneSegment in (_tile(0, 1).junction as RoadJunction).connectors:
		assert_eq(connector.conflicts.size(), 0)
	assert_eq((_tile(0, 1).junction as RoadJunction).connectors.size(), 2)


func test_u_turn_opening_exists_only_where_the_piece_says_so() -> void:
	var opening := _connector(2, 2, "w", "w")
	assert_not_null(opening, "the median opening allows a U-turn")
	assert_eq(opening.turn, Turn.UTURN)
	assert_true(opening.conflicts.has(_connector(2, 2, "e", "w", 0)), "a U-turn merges into oncoming traffic")
	assert_null(_connector(2, 0, "w", "w"), "no U-turn through a continuous median")


func test_stop_line_is_set_back_before_a_pedestrian_crossing() -> void:
	var with_crossing: LaneSegment = _tile(2, 3).arms["n"]["in"][0]
	var plain: LaneSegment = _tile(1, 1).arms["n"]["in"][0]
	assert_lt(with_crossing.stop_s, with_crossing.length - 4.0)
	assert_almost_eq(plain.stop_s, plain.length - RoadNetwork.STOP_BEFORE_BOX, 0.01)
	assert_gt(_network.crossings.size(), 4)


func test_minor_arm_is_marked_where_it_must_give_way() -> void:
	assert_true((_tile(2, 1).arms["n"]["in"][0] as LaneSegment).is_minor)
	assert_false((_tile(2, 1).arms["w"]["in"][0] as LaneSegment).is_minor)
	assert_eq((_tile(2, 1).junction as RoadJunction).control, "stop_minor")


func test_speed_limits_and_bump_zones() -> void:
	var residential: LaneSegment = _tile(1, 5).arms["n"]["in"][0]
	var main: LaneSegment = _tile(2, 0).arms["w"]["in"][0]
	assert_almost_eq(residential.speed_limit * 3.6, 30.0, 0.01)
	assert_almost_eq(main.speed_limit * 3.6, 60.0, 0.01)
	assert_eq(residential.slow_zones.size(), 1, "the bump makes a slow zone")
	var zone := residential.slow_zones[0]
	assert_almost_eq(residential.limit_at((zone.x + zone.y) * 0.5) * 3.6, RoadNetwork.BUMP_SPEED_KMH, 0.01)
	assert_almost_eq(residential.limit_at(0.5) * 3.6, 30.0, 0.01)
	assert_lt(_connector(2, 3, "w", "n").speed_limit, main.speed_limit, "turns are slower than the road")


func test_locate_finds_the_lane_under_a_point() -> void:
	var lane: LaneSegment = _tile(1, 1).arms["n"]["in"][0]
	var found := _network.locate(lane.position_at(5.0) + Vector2(0.4, 0))
	assert_eq(found.segment, lane)
	assert_almost_eq(found.s, 5.0, 0.01)
	assert_almost_eq(found.lateral, 0.4, 0.01)
	assert_eq(_network.locate(_network.cell_center(Vector2i(1, 2))), {}, "no lane in the middle of a block")
	assert_eq(_network.cell_at(_tile(2, 5).center), Vector2i(2, 5))


func test_signal_groups_are_never_green_together() -> void:
	var lights: SignalController = (_tile(2, 3).junction as RoadJunction).lights
	assert_not_null(lights)
	var seen := {"e": {}, "n": {}}
	var time := 0.0
	var previous_east := lights.state_for("e")
	while time < lights.cycle_length() * 2.0:
		var east := lights.state_for("e")
		var north := lights.state_for("n")
		assert_eq(lights.state_for("w"), east, "both main arms show the same light")
		assert_false(east != SignalController.State.RED and north != SignalController.State.RED,
			"main and side street are never open together at t=%.1f" % time)
		if east != previous_east and previous_east == SignalController.State.GREEN:
			assert_eq(east, SignalController.State.YELLOW, "green is followed by yellow")
		previous_east = east
		seen["e"][east] = true
		seen["n"][north] = true
		assert_gt(lights.seconds_left("e"), 0.0)
		lights.advance(0.25)
		time += 0.25
	assert_eq(seen["e"].size(), 3, "the main street sees all three lights")
	assert_eq(seen["n"].size(), 3)
