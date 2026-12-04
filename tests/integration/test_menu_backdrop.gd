extends GutTest
## المشهد خلف القائمة نسخة خفيفة من المدينة (القرار 231): بلا أجسام صلبة (وسجل عوائق المشاة باقٍ، القرار 258)،
## وأعداد قليلة من المرور والمشاة.


func test_the_menu_scene_is_built_light() -> void:
	var backdrop := MenuBackdrop.new()
	add_child_autofree(backdrop)
	await get_tree().process_frame
	var map := backdrop.map
	assert_true(map.backdrop)
	var menu: Dictionary = ContentDB.get_doc("perf_budget").quality.menu
	assert_lte(map.traffic.agents.size(), int(menu.vehicles))
	assert_gt(map.traffic.agents.size(), 0, "the streets still move")
	assert_lte(map.walkers.walkers.size(), int(menu.pedestrians))
	# مشاة القائمة كانوا يمشون في الجدران والأعمدة (القرار 258): السجل يُجمع قبل حذف الأجسام.
	assert_gt(map.walk_obstacles.size(), 100, "the walkers still go round walls and posts")
	assert_eq(map.walkers.obstacles, map.walk_obstacles)
	assert_false(is_instance_valid(map._static_body), "nothing to collide with behind a menu")
	assert_null(map.get_node("AdBoards").get_node_or_null("AdBodies"), "the billboards have no bodies either")
	assert_true(map.walk_obstacles.boxes.any(func(box: Dictionary) -> bool: return box.label == "ad_panel"),
		"the pavement panels still turn the walkers aside")
	assert_eq(map.layout.id, "city")
	# المشاة القليلون حول مدار الكاميرا، لا موزّعون على المدينة كلها حيث لا يراهم أحد.
	var focus := Vector2(backdrop._focus.x, backdrop._focus.z)
	assert_gt(map.walkers.walkers.size(), 0)
	for walker in map.walkers.walkers:
		assert_lt((walker.crossing.center as Vector2).distance_to(focus), 80.0, "a menu walker uses a crossing near the camera")


func test_a_driving_map_keeps_everything() -> void:
	var map := RoadMap.new()
	map.setup(ContentDB.get_doc("city"))
	add_child_autofree(map)
	assert_gt(map.walk_obstacles.size(), 100)
	assert_true(is_instance_valid(map._static_body))
	assert_not_null(map.get_node("AdBoards").get_node_or_null("AdBodies"), "a driving map keeps the billboard bodies")
