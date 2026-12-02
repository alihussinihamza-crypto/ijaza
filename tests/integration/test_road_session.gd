extends GutTest
## جلسة قيادة على خريطة الطرق: الخريطة تُبنى، المرور والمشاة يعملون مع سيارة اللاعب، والشوارع مغلقة الجوانب.

const SESSION_SCENE := "res://scenes/world/driving_session.tscn"

var _session: DrivingSession
var _map: RoadMap
var _saved_map: Variant
var _saved_record_path := ""


func before_all() -> void:
	_saved_map = GameSettings.value("game/map")
	# سجل السائق في الاختبارات ملف مستقل، حتى لا يُمَسّ سجل اللاعب.
	_saved_record_path = DriverRecord.save_path
	DriverRecord.save_path = "user://test_driver_record.json"


func before_each() -> void:
	SaveSystem.set_setting("game/map", "residential")
	SaveSystem.set_setting("game/vehicle", "")
	Localization.apply_locale("ar", false)
	_session = load(SESSION_SCENE).instantiate()
	add_child_autofree(_session)
	_map = _session.yard as RoadMap
	await _frames(20)


func after_all() -> void:
	SaveSystem.set_setting("game/map", _saved_map)
	if FileAccess.file_exists(DriverRecord.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DriverRecord.save_path))
	DriverRecord.save_path = _saved_record_path


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func test_residential_map_loads_with_traffic_and_pedestrians() -> void:
	assert_not_null(_map, "the residential map is built from road pieces")
	assert_eq(_session.map_id, "residential")
	assert_eq(Array(_map.network.errors), [])
	var settings: Dictionary = _map.layout.traffic
	assert_eq(_map.traffic.agents.size(), int(settings.vehicles), "traffic is spread over the map")
	assert_eq(_map._traffic_view.body_count(), _map.traffic.agents.size(), "every vehicle has a body")
	assert_eq(_map.walkers.walkers.size(), int(settings.pedestrians))
	assert_null(_map.cones, "no cones on the street")
	assert_false(_session.hud._yard_label.visible, "the cone counter is hidden")


func test_player_starts_on_a_lane_facing_along_it_with_nobody_on_top() -> void:
	var car := _session.car
	var found := _map.network.locate(Vector2(car.global_position.x, car.global_position.z))
	assert_false(found.is_empty(), "the car starts on a lane")
	assert_lt(found.lateral, 0.5)
	var lane: LaneSegment = found.segment
	var heading := Vector2(car.global_basis.z.x, car.global_basis.z.z)
	assert_gt(heading.dot(lane.direction_at(found.s)), 0.95, "facing the direction of travel")
	for agent in _map.traffic.agents:
		var distance := agent.position().distance_to(Vector2(car.global_position.x, car.global_position.z))
		assert_gt(distance, 8.0, "no vehicle is placed on the player")


func test_speed_limit_follows_the_road_under_the_car() -> void:
	assert_almost_eq(_session.speed_limit_kmh(), 30.0, 0.1, "residential street")
	await _frames(2)
	assert_almost_eq(_session.hud._dashboard.speed_limit, 30.0, 0.1, "shown on the dashboard")
	var main: LaneSegment = _map.network.tiles[Vector2i(2, 0)].arms["w"]["in"][1]
	var point := main.position_at(5.0)
	var heading := main.direction_at(5.0)
	_session.car.reset_to(Transform3D(Basis(Vector3.UP, atan2(heading.x, heading.y)), Vector3(point.x, 0.05, point.y)))
	await _frames(3)
	assert_almost_eq(_session.speed_limit_kmh(), 60.0, 0.1, "main street")
	var block := _map.network.cell_center(Vector2i(1, 2))
	assert_eq(_map.speed_limit_at(Vector3(block.x, 0, block.y)), 0.0, "no limit off the road")


func test_traffic_and_pedestrians_keep_moving_around_a_parked_player() -> void:
	var exited_before := _map.traffic.exited
	var start: Dictionary = {}
	for agent in _map.traffic.agents:
		start[agent] = agent.position()
	await _frames(60 * 25)
	var moved := 0
	for agent: TrafficAgent in start:
		if not _map.traffic.agents.has(agent) or agent.position().distance_to(start[agent]) > 5.0:
			moved += 1
	assert_gt(moved, start.size() * 0.6, "most vehicles have moved on in 25 seconds")
	assert_gt(_map.traffic.exited + _map.traffic.spawned, exited_before)
	assert_eq(_map.traffic.gridlock_removals, 0)
	assert_eq(_map._traffic_view.body_count(), _map.traffic.agents.size(), "bodies follow vehicles in and out")


func test_traffic_bodies_are_where_the_simulation_says() -> void:
	await _frames(30)
	for body: Node3D in get_tree().get_nodes_in_group("traffic"):
		var agent: TrafficAgent = body.get_meta("traffic_agent")
		if not _map.traffic.agents.has(agent):
			continue
		var point := agent.position()
		assert_almost_eq(body.global_position.x, point.x, 0.5)
		assert_almost_eq(body.global_position.z, point.y, 0.5)


func test_hitting_a_traffic_vehicle_stops_it_with_its_hazards_on() -> void:
	var car := _session.car
	var target: TrafficAgent = _map.traffic.agents[0]
	# المركبة تُثبَّت في مكانها، وسيارة اللاعب تصدمها من الخلف.
	target.crashed_timer = 0.5
	await _frames(5)
	var point := target.position()
	var heading := target.direction()
	var behind := point - heading * (target.length * 0.5 + car.body_size.z * 0.5 + 2.5)
	watch_signals(_map)
	car.reset_to(Transform3D(Basis(Vector3.UP, atan2(heading.x, heading.y)), Vector3(behind.x, 0.05, behind.y)))
	car.controls.handbrake = false
	car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	await _frames(15)
	target.crashed_timer = 2.0
	car.linear_velocity = car.global_basis.z * 5.0
	await _frames(60)
	assert_signal_emitted(_map, "traffic_hit")
	assert_gt(target.crashed_timer, 2.5, "the vehicle that was hit stands for a while")
	assert_true(target.hazards())
	assert_lt(car.speed_kmh(), 8.0, "the player's car was stopped by it")


## صاحب المشروع رأى شاخصتين في الموضع نفسه، واحدة فوق الأخرى.
func test_no_two_road_signs_share_a_spot() -> void:
	var feet: PackedVector3Array = _session.yard._posts.feet
	assert_gt(feet.size(), 10, "the quarter has its signs")
	var crowded := 0
	for i in feet.size():
		for j in range(i + 1, feet.size()):
			if feet[i].distance_to(feet[j]) < 2.5:
				crowded += 1
				gut.p("signs %.1f m apart at %s" % [feet[i].distance_to(feet[j]), feet[i]])
	assert_eq(crowded, 0)


func test_streets_are_closed_on_the_sides_without_a_road() -> void:
	var car := _session.car
	# عند تقاطع T على الشارع الرئيسي لا ذراع جنوبية: السيارة المتجهة جنوباً تُوقَف قبل أن تغادر الشارع.
	var tile: Dictionary = _map.network.tiles[Vector2i(2, 1)]
	var center: Vector2 = tile.center
	car.reset_to(Transform3D(Basis(Vector3.UP, PI), Vector3(center.x, 0.05, center.y)))
	car.controls.handbrake = false
	car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	_map.traffic.target_count = 0
	for agent in _map.traffic.agents.duplicate():
		_map.traffic._remove(agent)
	await _frames(10)
	car.linear_velocity = car.global_basis.z * 8.0
	await _frames(240)
	var travelled := center.y - car.global_position.z
	assert_lt(travelled, _map.network.tile_size * 0.5, "it cannot leave the street through the buildings")


func test_map_edge_stops_the_player() -> void:
	var car := _session.car
	var lane: LaneSegment = _map.network.exits[0]
	var point := lane.position_at(lane.length - 6.0)
	var heading := lane.direction_at(1.0)
	car.reset_to(Transform3D(Basis(Vector3.UP, atan2(heading.x, heading.y)), Vector3(point.x, 0.05, point.y)))
	car.controls.handbrake = false
	car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	await _frames(10)
	car.linear_velocity = car.global_basis.z * 6.0
	await _frames(180)
	var area := _map.network.bounds().grow(1.0)
	assert_true(area.has_point(Vector2(car.global_position.x, car.global_position.z)), "the player stays inside the map")


func test_signal_lamps_show_the_controller_state() -> void:
	assert_eq(_map._signal_heads.size(), 4, "one signal head per arm of the signalled crossing")
	await _frames(2)
	for head: Array in _map._signal_heads:
		var lights: SignalController = (head[0] as RoadJunction).lights
		var lamp: MeshInstance3D = head[2]
		var slots: Array[Vector3] = head[3]
		var state := lights.state_for(head[1])
		assert_eq(lamp.position, slots[RoadMap.SIGNAL_ROW[state]], "the lit lamp sits in the slot for its colour")


func test_training_yard_still_loads_when_chosen() -> void:
	SaveSystem.set_setting("game/map", "training_yard")
	var yard_session: DrivingSession = load(SESSION_SCENE).instantiate()
	add_child_autofree(yard_session)
	await _frames(5)
	assert_true(yard_session.yard is TrainingYard)
	assert_not_null(yard_session.yard.cones)
	assert_eq(yard_session.speed_limit_kmh(), 0.0, "no speed limit sign in the yard")


## مركبة تظهر من وراء الحد (EDGE_HIDDEN) وسيارة اللاعب فوقها: لا تصير صلبة حتى تفترقا،
## وإلا قذف المحرك السيارتين وسُجّل اصطدام لم يقع.
func test_a_vehicle_appearing_on_the_player_stays_ghost_until_they_part() -> void:
	var view := _map._traffic_view
	var target: TrafficAgent = _map.traffic.agents[0]
	var body := view._nodes[target] as AnimatableBody3D
	var collider := body.get_child(0) as CollisionShape3D
	# كأنها خرجت الآن من وراء الحد: بلا جسم.
	target.crashed_timer = 5.0
	body.visible = false
	body.set_meta(&"solid", false)
	collider.disabled = true
	var point := target.position()
	var heading := target.direction()
	_session.car.reset_to(Transform3D(Basis(Vector3.UP, atan2(heading.x, heading.y)), Vector3(point.x, 0.6, point.y)))
	await _frames(10)
	assert_true(body.visible, "it is shown")
	assert_true(collider.disabled, "but not solid while it overlaps the player's car")
	_session.car.reset_to(_map.spawn_pose)
	await _frames(5)
	assert_false(collider.disabled, "solid once they have parted")


func test_ground_boxes_overlap_test() -> void:
	var north := Vector2(0, 1)
	assert_true(TrafficView.boxes_overlap(Vector2.ZERO, north, Vector2(1, 2), Vector2(0, 3.9), north, Vector2(1, 2)))
	assert_false(TrafficView.boxes_overlap(Vector2.ZERO, north, Vector2(1, 2), Vector2(0, 4.1), north, Vector2(1, 2)))
	assert_false(TrafficView.boxes_overlap(Vector2.ZERO, north, Vector2(1, 2), Vector2(2.1, 0), north, Vector2(1, 2)))
	# مستدير ربع دورة: طوله صار على x.
	assert_true(TrafficView.boxes_overlap(Vector2.ZERO, north, Vector2(1, 2), Vector2(2.9, 0), Vector2(1, 0), Vector2(1, 2)))
	assert_false(TrafficView.boxes_overlap(Vector2.ZERO, north, Vector2(1, 2), Vector2(3.1, 0), Vector2(1, 0), Vector2(1, 2)))
