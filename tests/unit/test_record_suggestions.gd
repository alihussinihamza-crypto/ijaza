extends GutTest
## سجل السائق يقترح وحدات الأكاديمية من الأخطاء المتكررة: القاعدة والملاحظة تحملان رقم وحدتهما في rules.json.

const MENU_SCENE := "res://scenes/ui/boot_screen.tscn"
const RECORD := "user://test_suggestions_record.json"
const PROGRESS := "user://test_suggestions_academy.json"

const RULES := {
	"records": [{"id": "speeding", "unit": 6}, {"id": "red_light", "unit": 3}, {"id": "no_signal", "unit": 5}, {"id": "odd", "unit": 0}],
	"notes": [{"id": "tailgating", "unit": 6}, {"id": "no_mirror_check", "unit": 5}],
}

var _saved: Dictionary = {}


func before_all() -> void:
	_saved = {"record": DriverRecord.save_path, "progress": AcademyProgress.save_path}
	DriverRecord.save_path = RECORD
	AcademyProgress.save_path = PROGRESS


func before_each() -> void:
	for path: String in [RECORD, PROGRESS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Localization.apply_locale("ar", false)


func after_all() -> void:
	before_each()
	DriverRecord.save_path = _saved.record
	AcademyProgress.save_path = _saved.progress


func _record() -> DriverRecord:
	return DriverRecord.new({"starting_balance_iqd": 1000000})


func _violate(record: DriverRecord, rule_id: String, times: int = 1) -> void:
	for i in times:
		record.add_violation({"id": rule_id}, {"id": rule_id, "fine_iqd": 1000}, DriverRecord.SOURCE_OFFICER, "residential", "2026-12-01")


func test_one_mistake_is_not_a_pattern() -> void:
	var record := _record()
	_violate(record, "red_light")
	record.add_note("no_mirror_check")
	assert_eq(record.suggested_units(RULES), [], "nothing is suggested for a single slip")


func test_violations_and_notes_of_the_same_unit_add_up() -> void:
	var record := _record()
	_violate(record, "speeding")
	record.add_note("tailgating")
	_violate(record, "red_light", 3)
	var suggested := record.suggested_units(RULES)
	assert_eq(suggested.size(), 2)
	assert_eq(suggested[0], {"unit": 3, "count": 3}, "the most repeated first")
	assert_eq(suggested[1], {"unit": 6, "count": 2}, "a violation and a note on speed make two")


func test_the_list_is_short_and_ignores_what_points_at_no_unit() -> void:
	var record := _record()
	_violate(record, "odd", 5)
	_violate(record, "unknown_rule", 5)
	_violate(record, "speeding", 2)
	_violate(record, "red_light", 4)
	_violate(record, "no_signal", 3)
	assert_eq(record.suggested_units(RULES, 2, 2).map(func(item: Dictionary) -> int: return int(item.unit)), [3, 5])
	assert_eq(record.suggested_units(RULES, 4, 3).map(func(item: Dictionary) -> int: return int(item.unit)), [3], "a higher bar suggests less")


func test_every_rule_and_note_in_the_game_points_at_a_unit_that_exists() -> void:
	var doc := ContentDB.get_doc("rules")
	for entry: Dictionary in (doc.records as Array) + (doc.notes as Array):
		assert_false(ContentDB.find_record("lessons", "unit_%d" % int(entry.get("unit", 0))).is_empty(), "%s has its unit" % entry.id)
	var config: Dictionary = ContentDB.get_doc("academy").suggestions
	assert_gte(int(config.min_repeats), 2, "repeated means more than once")
	assert_gt(int(config.max_units), 0)


func test_the_record_screen_offers_the_unit_and_its_button_opens_it() -> void:
	var record := DriverRecord.load_saved(ContentDB.get_doc("rules").enforcement)
	var speeding: Dictionary = {}
	for rule: Dictionary in ContentDB.get_doc("rules").records:
		if rule.id == "speeding":
			speeding = rule
	_violate(record, "speeding", 2)
	record.add_note("tailgating")
	record.save()
	var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate()
	add_child_autofree(menu)
	await get_tree().process_frame
	menu._record_screen.open()
	var unit := ContentDB.find_record("lessons", "unit_%d" % int(speeding.unit))
	var button := menu._record_screen.find_child("Suggest_" + str(unit.id), true, false) as Button
	assert_not_null(button, "the unit on speed is suggested")
	button.pressed.emit()
	assert_false(menu._record_screen.visible, "the record closes")
	var screen: LicenceScreen = menu._academy
	assert_true(screen.visible)
	assert_eq(screen._title.text, tr("ACADEMY_UNIT") % int(unit.number) + "  " + str(unit.title.ar), "and the unit's page opens")
	menu.go_back()
	assert_false(screen.visible, "back returns to the menu")


func test_a_clean_record_shows_no_suggestions() -> void:
	var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate()
	add_child_autofree(menu)
	await get_tree().process_frame
	menu._record_screen.open()
	for unit: Dictionary in ContentDB.get_records("lessons"):
		assert_null(menu._record_screen.find_child("Suggest_" + str(unit.id), true, false))
