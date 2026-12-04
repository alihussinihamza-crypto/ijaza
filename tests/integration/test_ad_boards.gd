extends GutTest
## إعلانات الشوارع في الخرائط الحقيقية (AdBoards، القرارات 350 وما بعده): تُوضع بقواعد على كل خريطة طرق،
## لا تقف على شاخصة، وما يقف منها على الرصيف عائق يعرفه المشاة ويترك لهم ممراً.

const MAPS := ["residential", "downtown", "highway"]
## أقرب ما تقف إليه لوحة على الأرض من شاخصة (اختبار الشواخص يمنع شاختين ضمن 2.5 م).
const SIGN_CLEARANCE := 2.5
## ممر يبقى للمشاة بين لوح الرصيف وحافته: اللوح موازٍ للشارع لصق حاجز المحلات.
const WALKWAY := 1.6


func after_each() -> void:
	AdBoards.force_set = ""
	AdBoards.private_dir = "res://assets/ads/private/"


func _build(map_id: String) -> RoadMap:
	var map := RoadMap.new()
	map.set_physics_process(false)
	add_child_autofree(map)
	map.setup(ContentDB.get_doc(map_id))
	map.set_physics_process(false)
	return map


func _ads(map: RoadMap) -> AdBoards:
	return map.get_node("AdBoards") as AdBoards


func test_every_road_map_carries_ads_by_its_kind_of_street() -> void:
	var seen := {}
	for map_id: String in MAPS:
		var ads := _ads(_build(map_id))
		assert_not_null(ads, map_id + " has an AdBoards node")
		assert_gt(ads.placed.size(), 0, map_id + " has ads")
		for ad: Dictionary in ads.placed:
			seen[ad.type] = true
		# وجه لكل صيغة على الأكثر (نداء رسم واحد لكل مادة) وشبكة هياكل واحدة.
		var meshes := ads.find_children("*", "MeshInstance3D", false, false)
		assert_true(meshes.size() <= 3, map_id + ": %d meshes" % meshes.size())
	for type: String in ["billboard", "panel", "wall", "rooftop", "banner"]:
		assert_true(seen.has(type), type + " ads stand somewhere")


func test_ground_ads_keep_clear_of_traffic_signs() -> void:
	for map_id: String in MAPS:
		var map := _build(map_id)
		var posts: SignPosts = map.get("_posts")
		for ad: Dictionary in _ads(map).placed:
			if not (ad.type == "billboard" or ad.type == "panel"):
				continue
			var foot := Vector3((ad.position as Vector3).x, 0.0, (ad.position as Vector3).z)
			for sign_foot: Vector3 in posts.feet:
				var gap := Vector2(sign_foot.x - foot.x, sign_foot.z - foot.z).length()
				assert_true(gap >= SIGN_CLEARANCE, "%s: %s %.1f m from a sign" % [map_id, ad.type, gap])


## لوح الرصيف عائق في سجل المشاة، ويبقى بينه وبين حافة الرصيف ممر.
func test_pavement_panels_are_obstacles_with_a_walkway_beside_them() -> void:
	for map_id: String in ["residential", "downtown"]:
		var map := _build(map_id)
		var panels := _ads(map).placed.filter(func(ad: Dictionary) -> bool: return ad.type == "panel")
		assert_gt(panels.size(), 0, map_id + " has pavement panels")
		for ad: Dictionary in panels:
			var at := Vector2((ad.position as Vector3).x, (ad.position as Vector3).z)
			assert_true(map.walk_obstacles.blocks(at, 0.05), map_id + ": walkers know the panel")
			var hit := map.network.locate(at, 12.0)
			assert_false(hit.is_empty(), "a panel stands by a street")
			var segment: LaneSegment = hit.segment
			var profile: Dictionary = map.network.profiles[map.network.tiles[segment.cell].arms[segment.arm].profile]
			# بُعد اللوح عن محور الطريق: الحافة الداخلية للرصيف عند half_width.
			var centre_offset := _offset_from_axis(map, segment, at)
			var inner := centre_offset - float(profile.half_width) - 0.2
			assert_true(inner >= WALKWAY, "%s: %.2f m left between the panel and the kerb" % [map_id, inner])


func _offset_from_axis(map: RoadMap, segment: LaneSegment, at: Vector2) -> float:
	var tile: Dictionary = map.network.tiles[segment.cell]
	var outward: Vector2 = RoadNetwork.DIRS[segment.arm]
	var across := RoadNetwork.right_of(outward)
	return absf((at - (tile.center as Vector2)).dot(across))


func test_billboards_have_a_body_the_car_cannot_pass_through() -> void:
	var map := _build("highway")
	var ads := _ads(map)
	var body := ads.get_node("AdBodies") as StaticBody3D
	var billboards := ads.placed.filter(func(ad: Dictionary) -> bool: return ad.type == "billboard")
	assert_gt(billboards.size(), 0)
	assert_gt(body.get_child_count(), 0)
	for ad: Dictionary in billboards:
		var at: Vector3 = ad.position
		assert_true(map.network.bounds().has_point(Vector2(at.x, at.z)), "inside the map")
		# بعيدة عن الطريق: لا تعلو مسار سيارة.
		assert_true(map.network.locate(Vector2(at.x, at.z), 5.0).is_empty(), "off the carriageway")


## جهاز بناء جديد: بلا المجلد الخاص تُبنى الخريطة بالمجموعة العامة نفسها.
func test_a_map_builds_with_the_public_set_alone() -> void:
	AdBoards.private_dir = "res://assets/ads/no_such_folder/"
	var ads := _ads(_build("downtown"))
	assert_gt(ads.placed.size(), 0)
	for child in ads.find_children("AdFaces_*", "MeshInstance3D", false, false):
		var atlas := ((child as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("atlas") as Texture2D
		assert_true(atlas.resource_path.begins_with(AdBoards.PUBLIC_DIR), atlas.resource_path)


func test_the_city_shops_carry_banners_and_rooftop_boards() -> void:
	# طوابق المدينة 3.2 م لا 3.3: حين كان المحل يُعرف من ارتفاعه لم تأخذ المدينة راية ولا لوحة سطح.
	var ads := _ads(_build("city"))
	var seen := {}
	for ad: Dictionary in ads.placed:
		seen[ad.type] = int(seen.get(ad.type, 0)) + 1
	assert_gt(int(seen.get("banner", 0)), 3, "city shop streets have banners: %s" % seen)
	assert_gt(int(seen.get("rooftop", 0)), 0, "and rooftop boards: %s" % seen)

