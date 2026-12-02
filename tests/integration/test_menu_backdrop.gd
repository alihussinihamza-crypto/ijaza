extends GutTest
## المشهد خلف القائمة نسخة خفيفة من النجف (القرار 231): بلا أجسام صلبة (وسجل عوائق المشاة باقٍ، القرار 258)، والمقبرة بلا قبور،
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
	var cemetery := map.find_child("Solid_Cemetery", false, false) as MeshInstance3D
	assert_not_null(cemetery, "the cemetery ground and wall are still there")
	assert_lt(cemetery.mesh.get_faces().size() / 3, 200, "without its tombs")


func test_a_driving_map_keeps_everything() -> void:
	var map := RoadMap.new()
	map.setup(ContentDB.get_doc("najaf"))
	add_child_autofree(map)
	assert_gt(map.walk_obstacles.size(), 100)
	assert_true(is_instance_valid(map._static_body))
	var cemetery := map.find_child("Solid_Cemetery", false, false) as MeshInstance3D
	assert_gt(cemetery.mesh.get_faces().size() / 3, 2000, "about five hundred tombs")
