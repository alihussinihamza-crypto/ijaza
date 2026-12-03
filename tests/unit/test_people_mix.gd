extends GutTest
## خليط المشاة (القراران 330 و 331): من يمشي في كل شارع، والأطفال بزيّهم قرب المدرسة.


func _group_share(mix_name: String, group: String, count: int = 400) -> float:
	var turns := {}
	var hits := 0
	for slot in count:
		var record := PeopleModels.pick(mix_name, slot, turns)
		if group in (record.get("groups", []) as Array):
			hits += 1
	return float(hits) / count


func test_every_group_in_a_mix_has_people_and_every_person_is_in_a_mix() -> void:
	var people: Array = ContentDB.get_doc("people_models").get("people", [])
	var groups := {}
	for record: Dictionary in people:
		assert_gt((record.get("groups", []) as Array).size(), 0, "%s belongs to a group" % record.id)
		for group: String in record.get("groups", []):
			groups[group] = true
	var mixed := {}
	var mixes: Dictionary = ContentDB.get_doc("people_mix").get("mixes", {})
	for mix_name: String in mixes:
		for group: String in mixes[mix_name]:
			assert_has(groups, group, "mix %s names group %s that no one belongs to" % [mix_name, group])
			mixed[group] = true
	for group: String in groups:
		assert_has(mixed, group, "group %s walks in no mix" % group)


func test_every_map_style_has_a_mix() -> void:
	var mixes: Dictionary = ContentDB.get_doc("people_mix").get("mixes", {})
	assert_has(mixes, PeopleModels.default_mix())
	for style: String in ContentDB.get_doc("people_mix").get("map_styles", {}):
		assert_has(mixes, PeopleModels.mix_for_map({"style": style}), "style '%s'" % style)
	assert_eq(PeopleModels.mix_for_map({"style": "najaf"}), "najaf")
	assert_eq(PeopleModels.mix_for_map({"style": "downtown", "people_mix": "market"}), "market", "a map may name its mix")
	assert_eq(PeopleModels.mix_for_map({"style": "unheard_of"}), PeopleModels.default_mix())


func test_picks_follow_the_weights_and_repeat_the_same_way() -> void:
	if PeopleModels.records().size() < 20:
		pending("people models are not imported on this machine")
		return
	assert_gt(_group_share("school", "schoolchild"), 0.5, "a school crowd is mostly schoolchildren")
	assert_lt(_group_share("residential", "schoolchild"), 0.15)
	assert_eq(_group_share("najaf", "woman_modern"), 0.0, "no uncovered women in the holy city's crowd")
	var traditional := _group_share("residential", "man_dishdasha") + _group_share("residential", "man_shmagh") \
		+ _group_share("residential", "woman_abaya") + _group_share("residential", "woman_hijab")
	assert_gt(traditional, 0.45, "the Iraqi street: dishdasha, shmagh, abaya and hijab are most of the crowd")
	var first := []
	var second := []
	var turns_a := {}
	var turns_b := {}
	for slot in 30:
		first.append(PeopleModels.pick("downtown", slot, turns_a).id)
		second.append(PeopleModels.pick("downtown", slot, turns_b).id)
	assert_eq(first, second, "the same map gets the same crowd every time")


func test_a_crowd_is_varied() -> void:
	if PeopleModels.records().size() < 20:
		pending("people models are not imported on this machine")
		return
	var turns := {}
	var seen := {}
	var repeats := 0
	var last := ""
	for slot in 24:
		var id := str(PeopleModels.pick("residential", slot, turns).id)
		seen[id] = true
		if id == last:
			repeats += 1
		last = id
	assert_gt(seen.size(), 14, "24 walkers wear at least 15 different outfits")
	assert_lt(repeats, 2, "the same person rarely walks right after himself")


func test_children_start_near_a_school_zone() -> void:
	var view := PedestrianView.new()
	view.zones = [{"mix": "school", "at": [40.0, -20.0], "radius": 25.0}, {"mix": "university", "at": Vector2(-100, 0), "radius": 30.0}]
	assert_eq(view.mix_at(Vector2(50, -10), "residential"), "school")
	assert_eq(view.mix_at(Vector2(-110, 10), "residential"), "university")
	assert_eq(view.mix_at(Vector2(0, 0), "residential"), "residential")
	view.free()


func test_older_people_walk_slower_with_their_own_recorded_walk() -> void:
	var elders := (ContentDB.get_doc("people_models").get("people", []) as Array).filter(
		func(record: Dictionary) -> bool: return "elderly" in (record.get("groups", []) as Array))
	assert_gt(elders.size(), 2)
	for record: Dictionary in elders:
		assert_lt(float(record.get("pace", 1.0)), 0.9, "%s walks slower" % record.id)
		assert_lt(PeopleModels.walk_speed(record), PeopleModels.walk_speed(), "%s walk was recorded slower" % record.id)
		assert_has(ContentDB.get_doc("people_models").get("animations", {}), PeopleModels.motion_of(record))


func test_dyed_outfits_have_their_textures() -> void:
	for record: Dictionary in ContentDB.get_doc("people_models").get("people", []):
		if not record.has("look"):
			continue
		var path := PeopleModels.DIR + "%s/%s_body.png" % [PeopleModels.base_of(record), record.look]
		if not ResourceLoader.exists(PeopleModels.DIR + "%s/%s.fbx" % [PeopleModels.base_of(record), PeopleModels.base_of(record)]):
			continue
		assert_true(ResourceLoader.exists(path), "%s: %s" % [record.id, path])
