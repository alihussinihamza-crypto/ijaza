extends GutTest
## ملفات البيانات تُحمَّل كلها، والسجلات القانونية تحمل حقول المصدر والتحقق.

const DEVELOPER_EMAIL := "dr.ali.al.hussaini@ieee.org"
const DEVELOPER_PHONE := "+9647800002430"
const DEVELOPER_WEBSITE := "www.ali-hussaine.com"
const PACKAGE_ID := "com.alihussaine.ijaza"


func test_all_data_files_load() -> void:
	assert_eq(Array(ContentDB.load_errors), [])
	for doc_name: String in ContentDB.FILES:
		assert_false(ContentDB.get_doc(doc_name).is_empty(), "%s loaded" % doc_name)


func test_every_time_of_day_is_complete_and_named() -> void:
	var doc := ContentDB.get_doc("atmosphere")
	var presets: Dictionary = doc.get("presets", {})
	assert_has(presets, str(doc.get("default", "")), "the default time exists")
	for id: String in doc.get("order", []):
		assert_has(presets, id)
		var preset: Dictionary = presets[id]
		for key in ["label_key", "night", "sun_pitch", "sun_yaw", "sun_color", "sun_energy", "sky_top", "sky_horizon",
				"ambient_color", "ambient_energy", "fog_color", "fog_density", "cloud_cover"]:
			assert_has(preset, key, "%s.%s" % [id, key])
		assert_ne(tr(str(preset.label_key)), str(preset.label_key), "%s has a name in ui.csv" % id)
		assert_lt(float(preset.sun_pitch), 0.0, "the light comes from above")


func test_every_vehicle_class_points_at_car_models_that_exist() -> void:
	var models: Dictionary = ContentDB.get_doc("vehicle_models").get("models", {})
	assert_gt(models.size(), 5, "the converted car models are listed")
	for id: String in models:
		assert_true(ResourceLoader.exists(VehicleModels.DIR + id + ".gltf"), "%s has its mesh" % id)
		assert_true(ResourceLoader.exists(VehicleModels.DIR + id + ".png"), "%s has its texture" % id)
		# نموذج من شبكة واحدة (التكتك) بلا عجلات منفصلة: يصلح للمرور لا لسيارة اللاعب.
		var whole: bool = not models[id].has("wheelbase")
		for part in ["Full", "Body"] if whole else ["Full", "Body", "Wheel"]:
			assert_not_null(VehicleModels.mesh(id, part), "%s.%s" % [id, part])
		if not whole:
			assert_gt(float(models[id].wheelbase), 1.5)
	for record: Dictionary in ContentDB.get_records("traffic_vehicles"):
		assert_gt((record.get("models", []) as Array).size(), 0, "%s names its models" % record.id)
		for model: String in record.models:
			assert_has(models, model, "traffic class %s" % record.id)
	for record: Dictionary in ContentDB.get_records("vehicles"):
		assert_has(models, str(record.body.get("model", "")), "player car %s" % record.id)
		assert_true(models.get(str(record.body.get("model", "")), {}).has("wheelbase"), "a player car needs separate wheels")


func test_every_pedestrian_model_loads_with_its_walk_and_idle() -> void:
	var listed: Array = ContentDB.get_doc("people_models").get("people", [])
	assert_gt(listed.size(), 3)
	assert_eq(PeopleModels.records().size(), listed.size(), "every listed person has its files")
	for record: Dictionary in PeopleModels.records():
		var person := PeopleModels.instance(record)
		assert_not_null(person, str(record.id))
		var player := person.find_child("Player", true, false) as AnimationPlayer
		for action in PeopleModels.ANIMATIONS:
			assert_true(player.has_animation(action), "%s can %s" % [record.id, action])
			assert_eq(player.get_animation(action).loop_mode, Animation.LOOP_LINEAR)
		assert_eq(person.find_children("*", "MeshInstance3D", true, false).size(), 1, "one mesh per person")
		person.free()


func test_shop_signs_have_both_languages() -> void:
	var names: Array = ContentDB.get_doc("street_signs").get("shops", [])
	assert_gt(names.size(), 8)
	for entry: Dictionary in names:
		assert_ne(str(entry.get("ar", "")), "")
		assert_ne(str(entry.get("en", "")), "")


func test_missing_document_returns_empty() -> void:
	assert_eq(ContentDB.get_doc("no_such_document"), {})
	assert_eq(ContentDB.get_records("no_such_document"), [])


func test_load_json_rejects_missing_and_broken_files() -> void:
	assert_null(ContentDB.load_json("res://data/does_not_exist.json"))
	var path := "user://broken_test.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	assert_null(ContentDB.load_json(path))
	assert_push_error("broken_test.json")
	DirAccess.remove_absolute(path)


func test_developer_details_match_the_brief() -> void:
	var developer: Dictionary = ContentDB.get_doc("app_info").get("developer", {})
	assert_eq(developer.get("email"), DEVELOPER_EMAIL)
	assert_eq(developer.get("phone"), DEVELOPER_PHONE)
	assert_eq(developer.get("website"), DEVELOPER_WEBSITE)
	assert_eq(ContentDB.get_doc("app_info").get("package_id"), PACKAGE_ID)


func test_every_legal_record_carries_source_and_verification_fields() -> void:
	for doc_name in ContentDB.LEGAL_DOCS:
		var records := ContentDB.get_records(doc_name)
		assert_gt(records.size(), 0, "%s has records" % doc_name)
		for record: Dictionary in records:
			for field in ContentDB.LEGAL_REQUIRED_FIELDS:
				assert_true(record.has(field), "%s/%s has %s" % [doc_name, record.get("id"), field])
			assert_typeof(record.get("verified"), TYPE_BOOL)
			assert_false(str(record.get("article", "")).is_empty(),
				"%s/%s names its article" % [doc_name, record.get("id")])


func test_a_record_counts_as_verified_only_with_flag_source_and_date() -> void:
	var complete := {"verified": true, "source_url": "https://example.org/law", "verified_date": "2026-12-01"}
	assert_true(ContentDB.is_verified(complete))
	assert_false(ContentDB.is_verified({"verified": false, "source_url": "https://example.org/law", "verified_date": "2026-12-01"}))
	assert_false(ContentDB.is_verified({"verified": true, "source_url": "", "verified_date": "2026-12-01"}),
		"a verified flag without a source is not enough")
	assert_false(ContentDB.is_verified({"verified": true, "source_url": "https://example.org/law", "verified_date": null}),
		"a verified flag without a date is not enough")
	assert_false(ContentDB.is_verified({}))


func test_no_record_claims_verified_without_source_and_date() -> void:
	var total := 0
	var verified := 0
	for doc_name in ContentDB.LEGAL_DOCS:
		for record: Dictionary in ContentDB.get_records(doc_name):
			total += 1
			if record.get("verified") == true:
				assert_true(ContentDB.is_verified(record),
					"%s is flagged verified but lacks source or date" % record.get("id"))
			if ContentDB.is_verified(record):
				verified += 1
	assert_eq(ContentDB.count_unverified_legal_records(), total - verified)


## لكل مخالفة عقوبة: غرامة ثابتة بدنانير صحيحة، أو نص العقوبة حرفياً (حبس، غرامة بين حدّين...).
func test_violation_ids_are_unique_and_every_one_states_its_penalty() -> void:
	var seen := {}
	var records := ContentDB.get_records("violations")
	for record: Dictionary in records:
		var id: String = record.get("id", "")
		assert_false(seen.has(id), "duplicate violation id %s" % id)
		seen[id] = true
		assert_false(str(record.get("title", {}).get("ar", "")).is_empty(), "%s has its Arabic wording" % id)
		if record.has("fine_iqd"):
			var fine: float = record.fine_iqd
			assert_gt(fine, 0.0, "%s has a positive fine" % id)
			assert_eq(fine, floorf(fine), "%s fine is a whole number" % id)
		else:
			assert_false(str(record.get("penalty_text", {}).get("ar", "")).is_empty(), "%s states its penalty" % id)
	assert_eq(records.size(), 59, "the penalty table has 59 items")
	assert_eq(records[records.size() - 1].get("table_no"), 59.0, "items keep their table order")


func test_licence_category_definitions_cover_every_category() -> void:
	var definitions: Dictionary = ContentDB.find_record("law", "license_category_definitions").get("definitions_ar", {})
	var categories: Array = ContentDB.find_record("law", "license_categories_ages").get("categories", [])
	assert_eq(categories.size(), 7)
	for category: String in categories:
		assert_false(str(definitions.get(category, "")).is_empty(), "category %s is defined" % category)
	var target: String = ContentDB.get_doc("exam_config").get("target_license_category", {}).get("category", "")
	assert_true(definitions.has(target), "the game's target category is one of them")


func test_localized_picks_current_language_and_falls_back_to_arabic() -> void:
	var original := TranslationServer.get_locale()
	var field := {"ar": "عربي", "en": "English"}
	TranslationServer.set_locale("en")
	assert_eq(ContentDB.localized(field), "English")
	assert_eq(ContentDB.localized({"ar": "عربي"}), "عربي", "falls back to Arabic")
	TranslationServer.set_locale("ar")
	assert_eq(ContentDB.localized(field), "عربي")
	assert_eq(ContentDB.localized("plain"), "plain")
	assert_eq(ContentDB.localized(null), "")
	TranslationServer.set_locale(original)


func test_every_line_the_officer_says_is_in_the_voice_script() -> void:
	for line_id: String in [PoliceStop.LINE_GREETING, PoliceStop.LINE_WINDOW, PoliceStop.LINE_DOCUMENTS,
			PoliceStop.LINE_EXPLAIN, PoliceStop.LINE_FAREWELL, PoliceStop.LINE_IMPOUND,
			"officer_order_stop", "officer_salute"]:
		assert_false(ContentDB.vo_line(line_id).is_empty(), "%s has text" % line_id)
	assert_eq(ContentDB.vo_line("no_such_line"), "")


func test_voice_lines_follow_the_language_and_fall_back_to_arabic() -> void:
	var before := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	assert_eq(ContentDB.vo_line("officer_window"), "Lower the window, please.")
	TranslationServer.set_locale("ar")
	assert_ne(ContentDB.vo_line("officer_window"), "Lower the window, please.")
	TranslationServer.set_locale(before)


## الرشوة والسخرية من رجل المرور ممنوعتان في التصميم: الحوار لا خيار فيه غير الامتثال.
func test_the_stop_dialogue_offers_only_compliance() -> void:
	assert_eq(LawHud.OFFICER_BUTTONS.size(), 6, "one polite answer per line, no alternatives")
	for line_id: String in LawHud.OFFICER_BUTTONS:
		assert_false(tr(LawHud.OFFICER_BUTTONS[line_id]).is_empty())


func test_fines_shown_to_the_player_come_from_the_legal_records() -> void:
	for rule: Dictionary in ContentDB.get_records("rules"):
		assert_false(rule.has("fine_iqd"), "%s carries no amount of its own" % rule.id)
		assert_false(rule.has("article"), "%s carries no article of its own" % rule.id)
	assert_eq(LawHud.format_iqd(200000), "200,000")
	assert_eq(LawHud.format_iqd(1000000), "1,000,000")
	assert_eq(LawHud.format_iqd(950), "950")
	assert_eq(LawHud.format_iqd(-50000), "-50,000")
	var payment := ContentDB.find_record("law", "fine_payment_rule")
	assert_string_contains(LawHud.payment_rule_text(), str(int(payment.early_payment_window_hours)))
