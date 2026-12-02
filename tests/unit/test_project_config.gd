extends GutTest
## القرارات التقنية في الملخص مثبتة في إعدادات المشروع والتصدير.

const SENSOR_LANDSCAPE := 4
const ANDROID_PERMISSION_PREFIX := "permissions/"

var _preset := ConfigFile.new()


func before_all() -> void:
	_preset.load("res://export_presets.cfg")


func _option(key: String, default: Variant = null) -> Variant:
	return _preset.get_value("preset.0.options", key, default)


func test_orientation_is_landscape_only() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/handheld/orientation"), SENSOR_LANDSCAPE)


func test_physics_runs_at_fixed_60_with_jolt() -> void:
	assert_eq(ProjectSettings.get_setting("physics/common/physics_ticks_per_second"), 60)
	assert_eq(ProjectSettings.get_setting("physics/3d/physics_engine"), "Jolt Physics")


func test_renderer_is_the_lightweight_one_for_weak_phones() -> void:
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile"),
		"gl_compatibility")


func test_android_package_and_architectures() -> void:
	assert_eq(_preset.get_value("preset.0", "platform"), "Android")
	assert_eq(_option("package/unique_name"), ContentDB.get_doc("app_info").get("package_id"))
	assert_true(_option("architectures/arm64-v8a"))
	assert_true(_option("architectures/armeabi-v7a"))
	assert_false(_option("architectures/x86", false))
	assert_false(_option("architectures/x86_64", false))


## الاهتزاز هو الإذن الوحيد المسموح: لا يسأل المستخدم ولا يمسّ بياناته.
func test_android_build_requests_only_the_vibration_permission() -> void:
	var granted: Array = []
	for key in _preset.get_section_keys("preset.0.options"):
		if key.begins_with(ANDROID_PERMISSION_PREFIX):
			var value: Variant = _option(key)
			if value == true or (value is PackedStringArray and not value.is_empty()):
				granted.append(key)
	assert_eq(granted, ["permissions/vibrate"])


func test_dev_only_folders_are_excluded_from_the_build() -> void:
	var excluded := str(_preset.get_value("preset.0", "exclude_filter", ""))
	for folder in ["tests/*", "addons/gut/*", "docs/*", "tools/*"]:
		assert_string_contains(excluded, folder)


## جمل رجل المرور تُقرأ من ملف CSV خام، فيجب أن يدخل التطبيق صراحةً.
func test_the_voice_script_ships_with_the_build() -> void:
	assert_string_contains(str(_preset.get_value("preset.0", "include_filter", "")), "data/vo_script.csv")
	assert_false(str(_preset.get_value("preset.0", "exclude_filter", "")).contains("vo_script"))


func test_perf_budget_exists_for_every_planned_scene() -> void:
	var scenes: Dictionary = ContentDB.get_doc("perf_budget").get("scenes", {})
	for scene_id in ["boot", "training_yard", "residential", "downtown", "highway", "najaf"]:
		assert_true(scenes.has(scene_id), "budget for %s" % scene_id)
		for limit in ["min_fps", "max_draw_calls", "max_primitives", "max_texture_mem_mb"]:
			assert_true(scenes.get(scene_id, {}).has(limit), "%s.%s" % [scene_id, limit])


func test_over_budget_check_respects_direction() -> void:
	var hud_script := load("res://scripts/ui/perf_hud.gd")
	assert_true(hud_script.is_over_budget(25.0, 30, true), "25 fps is under a 30 fps floor")
	assert_false(hud_script.is_over_budget(60.0, 30, true))
	assert_true(hud_script.is_over_budget(90.0, 80, false), "90 draw calls is over an 80 cap")
	assert_false(hud_script.is_over_budget(80.0, 80, false))
	assert_false(hud_script.is_over_budget(999.0, null, false), "no limit means no warning")
