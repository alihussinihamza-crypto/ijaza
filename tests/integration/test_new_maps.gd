extends GutTest
## «القيادة النظيفة» على خريطتَي المرحلة 5: سائق آلي ملتزم يقود السيارة الحقيقية،
## والمطلوب صفر مخالفات وصفر ملاحظات. أي قاعدة تظلم سائقاً ملتزماً على هندسة جديدة تظهر هنا.

const SESSION_SCENE := "res://scenes/world/driving_session.tscn"
const AutoDriver := preload("res://tests/support/auto_driver.gd")
const RECORD_PATH := "user://test_driver_record.json"

var _saved_map: Variant
var _saved_path := ""


func before_all() -> void:
	_saved_map = GameSettings.value("game/map")
	_saved_path = DriverRecord.save_path
	DriverRecord.save_path = RECORD_PATH


func after_all() -> void:
	SaveSystem.set_setting("game/map", _saved_map)
	DriverRecord.save_path = _saved_path
	if FileAccess.file_exists(RECORD_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RECORD_PATH))


func after_each() -> void:
	get_tree().paused = false


## يفتح خريطة ويقود عليها مساراً. empty: بلا مرور ولا مشاة.
func _careful_drive(map_id: String, turns: Array, seconds: float, empty: bool) -> Dictionary:
	if FileAccess.file_exists(RECORD_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RECORD_PATH))
	SaveSystem.set_setting("game/map", map_id)
	SaveSystem.set_setting("game/vehicle", "")
	var session: DrivingSession = load(SESSION_SCENE).instantiate()
	add_child_autofree(session)
	session.hud.set_process(false)
	var map := session.yard as RoadMap
	var law := session.law
	if empty:
		map.traffic.target_count = 0
		for agent in map.traffic.agents.duplicate():
			map.traffic._remove(agent)
		map.walkers.walkers.clear()
	for i in 20:
		await get_tree().physics_frame
	var spawn: Dictionary = map.layout.spawn
	var lanes: Array = map.network.tiles[Vector2i(spawn.cell[0], spawn.cell[1])].arms[spawn.arm][spawn.direction]
	var driver := AutoDriver.new(session.car, AutoDriver.plan(map.network, lanes[lanes.size() - 1], turns))
	driver.on_mirror = session.note_mirror_checked
	driver.vehicles = func() -> Array: return law.last_observation.vehicles if law.last_observation != null else []
	driver.walkers = func() -> Array: return map.traffic.pedestrians_on_road
	driver.network = map.network
	driver.prepare()
	var seen: Array = []
	law.engine.violation.connect(func(rule_id: String, details: Dictionary) -> void:
		seen.append("%s at cell %s, %.0f s, %.0f km/h" % [rule_id, details.get("cell"), law.time, session.car.speed_kmh()]))
	var fastest := 0.0
	var frames := int(seconds * 60.0)
	for i in frames:
		driver.step(1.0 / 60.0)
		fastest = maxf(fastest, session.car.speed_kmh())
		await get_tree().physics_frame
		if driver.finished or law.ended:
			break
	var result := {"finished": driver.finished, "at": driver.index, "of": driver.route.size(), "seen": seen,
		"detected": Array(law.engine.detected), "notes": Array(law.engine.notes), "accidents": law.accidents_in_drive,
		"hints": Array(law.engine.hints), "fastest": fastest, "checkpoints": law.engine.checkpoints_passed}
	session.queue_free()
	await get_tree().physics_frame
	return result


func test_a_careful_round_of_the_city_centre_is_charged_with_nothing() -> void:
	var result: Dictionary = await _careful_drive("downtown", ["s", "e", "e", "n", "n", "w", "w", "s"], 300.0, true)
	assert_true(result.finished, "the round was completed (stopped at segment %d of %d)" % [result.at, result.of])
	assert_eq(result.seen, [], "no violation on a careful round")
	assert_eq(result.notes, [], "and no remark from the instructor")
	assert_eq(result.accidents, 0)


func test_a_careful_run_down_the_highway_passes_the_checkpoint_properly() -> void:
	var turns: Array = []
	for i in 18:
		turns.append("e")
	var result: Dictionary = await _careful_drive("highway", turns, 240.0, true)
	gut.p("highway: fastest %.0f km/h, hints %s" % [result.fastest, result.hints])
	assert_true(result.finished, "the run was completed (stopped at segment %d of %d)" % [result.at, result.of])
	assert_eq(result.seen, [], "no violation")
	assert_eq(result.notes, [], "no remark: he slowed for the checkpoint in time")
	assert_eq(result.checkpoints, 1, "one checkpoint, passed properly")
	assert_gt(result.fastest, 80.0, "and it is a highway: he did reach highway speed")
	assert_eq(result.accidents, 0)


func test_a_careful_round_of_the_city_centre_in_traffic() -> void:
	var result: Dictionary = await _careful_drive("downtown", ["s", "e", "e", "n", "n", "w", "w", "s"], 420.0, false)
	assert_true(result.finished, "the round was completed (stopped at segment %d of %d)" % [result.at, result.of])
	assert_eq(result.seen, [], "no violation on a careful round in traffic")
	assert_eq(result.notes, [], "and no remark")
	assert_eq(result.accidents, 0)
