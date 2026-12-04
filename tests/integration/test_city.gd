extends GutTest
## المدينة (القرارات 301 إلى 304): الأماكن المسمّاة تبدأ القيادة عندها، واختيارها من القائمة يصل إلى مشهد القيادة،
## والسوق بطيء ومزدحم، والمعالم مبنية بلوحاتها.

var _map: RoadMap


func _city() -> Dictionary:
	return ContentDB.get_doc("city")


func _build(place_id := "") -> RoadMap:
	var map := RoadMap.new()
	map.place_id = place_id
	map.setup(_city())
	add_child_autofree(map)
	return map


func test_every_place_has_a_name_and_starts_on_a_road() -> void:
	var network := RoadNetwork.new()
	network.build(_city(), ContentDB.get_doc("road_pieces"))
	var places: Array = _city().get("places", [])
	assert_gt(places.size(), 8)
	var ids := {}
	for place: Dictionary in places:
		assert_false(ids.has(place.id), "%s is listed once" % place.id)
		ids[place.id] = true
		assert_ne(tr(str(place.key)), str(place.key), "%s has a name in ui.csv" % place.id)
		var tile: Dictionary = network.tiles.get(Vector2i(int(place.spawn.cell[0]), int(place.spawn.cell[1])), {})
		assert_true(tile.get("arms", {}).has(place.spawn.arm), "%s starts on a road arm" % place.id)
	for kind: String in ["souq", "school", "university", "hospital", "mosque", "park"]:
		assert_true(places.any(func(p: Dictionary) -> bool: return p.kind == kind), "the city has a " + kind)


func test_a_drive_starts_at_the_chosen_place() -> void:
	var first := _build()
	var at_souq := _build("souq")
	var cell: Array = first.place("souq").spawn.cell
	var centre := first.network.cell_center(Vector2i(int(cell[0]), int(cell[1])))
	var start := Vector2(at_souq.spawn_pose.origin.x, at_souq.spawn_pose.origin.z)
	assert_lt(start.distance_to(centre), first.network.tile_size * 0.75, "the car starts at the souq")
	assert_gt(Vector2(first.spawn_pose.origin.x, first.spawn_pose.origin.z).distance_to(start), 50.0, "not at the default start")


func test_the_souq_is_slow_and_crowded() -> void:
	var network := RoadNetwork.new()
	network.build(_city(), ContentDB.get_doc("road_pieces"))
	var slow := 0
	for segment in network.segments:
		for zone: Vector3 in segment.slow_zones:
			if zone.z < 20.0 / 3.6:
				slow += 1
	assert_gt(slow, 3, "souq lanes carry a slow zone for the traffic")
	var crowded := network.crossings.filter(func(c: Dictionary) -> bool: return int(c.crowd) > 1)
	assert_gt(crowded.size(), 2, "souq, school and campus crossings draw more walkers")


func test_landmarks_carry_their_boards() -> void:
	var map := _build()
	var boards := {}
	for child in map.get_children():
		if child is Label3D:
			boards[(child as Label3D).text] = true
	for key: String in ["BOARD_SCHOOL", "BOARD_UNIVERSITY", "BOARD_HOSPITAL", "BOARD_EMERGENCY", "BOARD_MOSQUE"]:
		assert_true(boards.has(key), key)
		assert_ne(tr(key), key, key + " is in ui.csv")
	assert_gt(map.walk_obstacles.size(), 500)


func test_the_menu_picker_hands_the_place_to_the_drive() -> void:
	var menu: Control = (load("res://scenes/ui/boot_screen.tscn") as PackedScene).instantiate()
	add_child_autofree(menu)
	await get_tree().process_frame
	assert_false(menu.places_open())
	(menu.find_child("CityButton", true, false) as Button).pressed.emit()
	assert_true(menu.places_open())
	assert_not_null(menu.find_child("Place_hospital", true, false))
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(menu.places_open(), "back closes the picker first")
	assert_false(menu.exit_dialog_open())
