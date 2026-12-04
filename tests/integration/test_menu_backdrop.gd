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
	assert_eq(map.layout.id, "city")


func test_a_driving_map_keeps_everything() -> void:
	var map := RoadMap.new()
	map.setup(ContentDB.get_doc("city"))
	add_child_autofree(map)
	assert_gt(map.walk_obstacles.size(), 100)
	assert_true(is_instance_valid(map._static_body))
