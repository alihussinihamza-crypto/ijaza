extends GutTest
## التحديات اليومية: سلامة الملف، اختيار اليوم من التاريخ وحده، وزمن الخطوة وشروط الفشل في MissionRunner.

func _pool() -> Array:
	return ContentDB.get_records("challenges")


func test_every_challenge_is_a_well_formed_mission_on_known_facts() -> void:
	var seen := {}
	assert_gte(_pool().size(), 6, "enough to change from day to day")
	for challenge: Dictionary in _pool():
		assert_false(seen.has(challenge.id), "duplicate id %s" % challenge.id)
		seen[challenge.id] = true
		assert_true(ContentDB.find_record("missions", str(challenge.id)).is_empty(), "%s does not clash with an Academy mission" % challenge.id)
		assert_false(ContentDB.get_doc(str(challenge.map)).is_empty(), "%s has its map" % challenge.id)
		assert_gt(int(challenge.reward_iqd), 0)
		assert_true(DailyChallenges.is_challenge(challenge))
		for field: String in ["title", "brief"]:
			assert_ne(str(challenge[field].ar), "")
			assert_ne(str(challenge[field].en), "")
		if challenge.has("time"):
			assert_has(Atmosphere.time_ids(), challenge.time)
		if challenge.has("weather"):
			assert_has(Atmosphere.weather_ids(), challenge.weather)
		assert_gt((challenge.steps as Array).size(), 0)
		for step: Dictionary in challenge.steps:
			assert_ne(str(step.text.ar), "", "%s.%s" % [challenge.id, step.id])
			assert_ne(str(step.text.en), "", "%s.%s" % [challenge.id, step.id])
			assert_gt((step.all as Array).size(), 0)
			for condition: Dictionary in (step.all as Array) + (step.get("fail", []) as Array):
				assert_has(DrivingSession.MISSION_FACTS, condition.key, "%s.%s" % [challenge.id, step.id])
			for key: String in step.get("reset_on", []):
				assert_has(DrivingSession.MISSION_FACTS, key)
			for condition: Dictionary in step.get("fail", []):
				assert_ne(tr("CHALLENGE_FAIL_" + str(condition.key).to_upper()), "CHALLENGE_FAIL_" + str(condition.key).to_upper(),
					"failing on %s is explained on screen" % condition.key)
	for mission: Dictionary in ContentDB.get_records("missions"):
		assert_false(DailyChallenges.is_challenge(mission), "an Academy mission is not a challenge")


func test_the_brief_challenges_that_can_be_built_are_there() -> void:
	for id: String in ["c_fuel_economy", "c_timed_parking", "c_vip", "c_rush_hour"]:
		assert_false(DailyChallenges.find(id).is_empty(), id)
	assert_gt(float(DailyChallenges.find("c_rush_hour").traffic_scale), 1.0, "rush hour is denser traffic")
	var timed := false
	for step: Dictionary in DailyChallenges.find("c_timed_parking").steps:
		timed = timed or float(step.get("time_limit_s", 0.0)) > 0.0
	assert_true(timed, "timed parking has a clock")


func test_the_day_alone_picks_the_challenges() -> void:
	var per_day := int(ContentDB.get_doc("challenges").per_day)
	assert_between(per_day, 4, 6)
	var today := DailyChallenges.for_date("2026-12-01")
	assert_eq(today.size(), per_day)
	assert_eq(DailyChallenges.for_date("2026-12-01"), today, "the same date deals the same challenges")
	var ids := {}
	for challenge: Dictionary in today:
		ids[challenge.id] = true
	assert_eq(ids.size(), per_day, "no challenge twice in a day")
	# على مدى شهر: الأيام تختلف، وكل تحدٍّ يأتي دوره.
	var offered := {}
	var different_days := 0
	for day in range(1, 31):
		var dealt := DailyChallenges.for_date("2026-12-%02d" % day)
		for challenge: Dictionary in dealt:
			offered[challenge.id] = true
		if dealt != today:
			different_days += 1
	assert_gt(different_days, 20, "the set changes from day to day")
	assert_eq(offered.size(), _pool().size(), "every challenge comes up within a month")
	assert_eq(DailyChallenges.for_date("2026-12-01", 2).size(), 2)
	assert_eq(DailyChallenges.for_date("2026-12-01", 99).size(), _pool().size())


func test_rush_hour_gets_a_busier_copy_of_the_map_and_leaves_the_map_alone() -> void:
	var layout := ContentDB.get_doc("residential")
	var before := int(layout.traffic.vehicles)
	var busy := DailyChallenges.scaled_layout(layout, "c_rush_hour")
	var scale := float(DailyChallenges.find("c_rush_hour").traffic_scale)
	assert_eq(int(busy.traffic.vehicles), roundi(before * scale))
	assert_gt(int(busy.traffic.pedestrians), int(layout.traffic.pedestrians))
	assert_eq(int(ContentDB.get_doc("residential").traffic.vehicles), before, "the map file's own numbers are untouched")
	assert_same(DailyChallenges.scaled_layout(layout, "c_vip"), layout, "other challenges use the map as it is")
	assert_same(DailyChallenges.scaled_layout(layout, ""), layout)
	assert_same(DailyChallenges.scaled_layout(ContentDB.get_doc("downtown"), "c_rush_hour"), ContentDB.get_doc("downtown"), "a request left over for another map does not crowd this one")
	assert_same(DailyChallenges.scaled_layout(ContentDB.get_doc("training_yard"), "c_rush_hour"), ContentDB.get_doc("training_yard"), "a map with no traffic stays as it is")


func test_ten_minutes_of_rush_hour_traffic_still_flow() -> void:
	# الحي بمرور ساعة الذروة: المحاكاة نفسها التي تُفحص بها الخرائط، بعدد المركبات المكثَّف.
	var layout := DailyChallenges.scaled_layout(ContentDB.get_doc("residential"), "c_rush_hour")
	var network := RoadNetwork.new()
	network.build(layout, ContentDB.get_doc("road_pieces"))
	var sim := TrafficSim.new()
	sim.setup(network, ContentDB.get_records("traffic_vehicles"), int(layout.traffic.vehicles), float(layout.traffic.chaos), 11)
	sim.populate()
	var step := 1.0 / 20.0
	var longest := 0.0
	var moving := 0
	var samples := 0
	for i in int(600.0 / step):
		sim.step(step)
		for agent in sim.agents:
			longest = maxf(longest, agent.stationary_time)
			samples += 1
			moving += 1 if agent.speed > 1.0 else 0
	gut.p("rush hour, 10 min: %d vehicles, spawned %d, exited %d, longest stop %.0f s, moving %.0f%%" % [
		sim.agents.size(), sim.spawned, sim.exited, longest, 100.0 * moving / maxf(samples, 1)])
	assert_eq(sim.gridlock_removals, 0, "no vehicle had to be removed for being stuck")
	assert_lt(longest, 120.0)
	assert_gt(sim.exited, 10, "traffic flows through")


# --- زمن الخطوة وشروط الفشل ----------------------------------------------------

const TIMED := {"id": "t", "steps": [
	{"id": "one", "all": [{"key": "parked_bay", "is": "a"}], "time_limit_s": 10, "fail": [{"key": "cones_knocked", "gain": 1}]},
	{"id": "two", "all": [{"key": "distance_m", "gain": 100}], "fail": [{"key": "fuel_ml", "gain": 50}]},
]}


func _facts(extra: Dictionary = {}) -> Dictionary:
	var facts := {"parked_bay": "", "cones_knocked": 0, "distance_m": 0.0, "fuel_ml": 0.0}
	facts.merge(extra, true)
	return facts


func test_a_step_that_runs_out_of_time_fails_the_attempt() -> void:
	var runner := MissionRunner.new(TIMED)
	watch_signals(runner)
	runner.step(4.0, _facts())
	assert_almost_eq(runner.time_left(), 6.0, 0.001)
	runner.step(7.0, _facts())
	assert_true(runner.has_failed)
	assert_signal_emitted_with_parameters(runner, "failed", ["time"])
	runner.step(1.0, _facts({"parked_bay": "a"}))
	assert_eq(runner.index, 0, "nothing more happens until the attempt is restarted")
	assert_signal_emit_count(runner, "failed", 1)
	runner.restart()
	assert_false(runner.has_failed)
	assert_almost_eq(runner.time_left(), 10.0, 0.001, "a fresh clock")
	runner.step(1.0, _facts({"parked_bay": "a"}))
	assert_eq(runner.index, 1, "in time this time")
	assert_eq(runner.time_left(), -1.0, "the second step has no clock")


func test_a_fail_condition_names_what_went_wrong_and_counts_from_the_step() -> void:
	var runner := MissionRunner.new(TIMED)
	watch_signals(runner)
	runner.step(1.0, _facts({"cones_knocked": 2}))
	assert_false(runner.has_failed, "cones already down before the step began are not held against it")
	runner.step(1.0, _facts({"cones_knocked": 3}))
	assert_true(runner.has_failed)
	assert_signal_emitted_with_parameters(runner, "failed", ["cones_knocked"])
	runner.restart()
	runner.step(1.0, _facts({"fuel_ml": 40.0}))
	runner.step(1.0, _facts({"fuel_ml": 45.0, "parked_bay": "a"}))
	assert_eq(runner.index, 1)
	# الوقود يُعدّ من بداية الخطوة الثانية: 45 مل قبلها لا تُحسب عليها.
	runner.step(1.0, _facts({"fuel_ml": 90.0, "distance_m": 50.0}))
	assert_false(runner.has_failed)
	runner.step(1.0, _facts({"fuel_ml": 96.0, "distance_m": 60.0}))
	assert_true(runner.has_failed, "more than 50 ml since the step began")


func test_an_academy_mission_with_no_clock_never_fails() -> void:
	var runner := MissionRunner.new(ContentDB.find_record("missions", "m_unit_2"))
	watch_signals(runner)
	for i in 50:
		runner.step(60.0, {"distance_m": 0.0})
	assert_false(runner.has_failed)
	assert_eq(runner.time_left(), -1.0)
	assert_signal_not_emitted(runner, "failed")
