extends GutTest
## حارس الأداء ودقة العرض الافتراضية، وقاعدة «لا متغيرات نسخة في المظلّلات».

const KEYS: PackedStringArray = [
	"graphics/mirrors", "graphics/resolution_scale", "graphics/shadows", "graphics/glow", "graphics/auto_quality",
]
const CONFIG := {
	"min_fps": 29, "warmup_s": 1.0, "window_s": 2.0, "settle_s": 1.0, "ignore_frame_over_s": 0.25,
	"steps": [
		{"key": "graphics/glow", "value": false},
		{"key": "graphics/resolution_scale", "value": 0.75},
		{"key": "graphics/shadows", "value": false},
		{"key": "graphics/resolution_scale", "value": 0.6},
		{"key": "graphics/mirrors", "value": 1},
	],
}

var _saved := {}


func before_each() -> void:
	for key: String in KEYS:
		_saved[key] = SaveSystem.get_setting(key)
	SaveSystem.set_setting("graphics/mirrors", 3)
	SaveSystem.set_setting("graphics/resolution_scale", 1.0)
	SaveSystem.set_setting("graphics/shadows", true)
	SaveSystem.set_setting("graphics/glow", true)
	SaveSystem.set_setting("graphics/auto_quality", true)


func after_each() -> void:
	for key: String in KEYS:
		SaveSystem.set_setting(key, _saved[key])


func _governor() -> QualityGovernor:
	var governor := QualityGovernor.new(CONFIG)
	autofree(governor)
	return governor


## يشغّل الحارس مدة بعدد إطارات ثابت في الثانية، ويعيد ما خفّفه بالترتيب.
func _run(governor: QualityGovernor, fps: float, seconds: float) -> Array:
	var lowered: Array = []
	for i in int(seconds * fps):
		var key := governor.observe(1.0 / fps)
		if key != "":
			lowered.append(key)
	return lowered


func test_smooth_game_is_left_alone() -> void:
	assert_eq(_run(_governor(), 60.0, 30.0), [])
	assert_eq(_run(_governor(), 30.0, 30.0), [], "30 fps is the budget, not a fault")
	assert_true(GameSettings.value("graphics/glow"))
	assert_eq(float(GameSettings.value("graphics/resolution_scale")), 1.0)


func test_slow_game_loses_one_thing_at_a_time_cheapest_first() -> void:
	var governor := _governor()
	# 25 إطاراً: ما قاسه صاحب المشروع في قائمة 0.4.0.
	assert_eq(_run(governor, 25.0, 3.5), ["graphics/glow"])
	assert_false(GameSettings.value("graphics/glow"))
	assert_true(GameSettings.value("graphics/shadows"), "one step, then measure again")
	assert_eq(_run(governor, 25.0, 3.5), ["graphics/resolution_scale"])
	assert_eq(float(GameSettings.value("graphics/resolution_scale")), 0.75)


func test_it_stops_lowering_once_the_game_is_smooth() -> void:
	var governor := _governor()
	_run(governor, 25.0, 3.5)
	assert_eq(_run(governor, 45.0, 30.0), [])
	assert_true(GameSettings.value("graphics/shadows"))


func test_it_runs_out_of_steps_and_then_does_nothing() -> void:
	var governor := _governor()
	var lowered := _run(governor, 20.0, 60.0)
	assert_eq(lowered, ["graphics/glow", "graphics/resolution_scale", "graphics/shadows", "graphics/resolution_scale", "graphics/mirrors"])
	assert_eq(float(GameSettings.value("graphics/resolution_scale")), 0.6)
	assert_eq(int(GameSettings.value("graphics/mirrors")), 1)
	assert_true(governor.next_step().is_empty())


func test_steps_already_taken_by_the_player_are_skipped() -> void:
	SaveSystem.set_setting("graphics/glow", false)
	SaveSystem.set_setting("graphics/resolution_scale", 0.6)
	assert_eq(_run(_governor(), 25.0, 3.5), ["graphics/shadows"])
	assert_eq(float(GameSettings.value("graphics/resolution_scale")), 0.6, "never raised")


func test_player_can_switch_it_off() -> void:
	SaveSystem.set_setting("graphics/auto_quality", false)
	assert_eq(_run(_governor(), 15.0, 30.0), [])
	assert_true(GameSettings.value("graphics/glow"))


func test_a_long_frame_is_not_slow_play() -> void:
	var governor := _governor()
	_run(governor, 60.0, 2.0)
	# عودة التطبيق من الخلفية: إطار واحد طوله ثوانٍ.
	assert_eq(governor.observe(4.0), "")
	assert_eq(_run(governor, 60.0, 10.0), [])


func test_shipped_steps_name_real_settings() -> void:
	var steps: Array = ContentDB.get_doc("perf_budget").get("governor", {}).get("steps", [])
	assert_gt(steps.size(), 0)
	for step: Dictionary in steps:
		assert_true(GameSettings.QUALITY_KEYS.has(str(step.get("key", ""))), str(step))
		assert_true(GameSettings.DEFAULTS.has(str(step.get("key", ""))), str(step))


func test_default_render_scale_keeps_tall_phone_screens_affordable() -> void:
	assert_eq(GameSettings.scale_for_height(720), 1.0)
	assert_eq(GameSettings.scale_for_height(1100), 0.75, "the owner's phone")
	assert_eq(GameSettings.scale_for_height(1440), 0.6)
	assert_eq(GameSettings.scale_for_height(2160), 0.6)


## متغيرات النسخة (instance uniform) خلطت ألوان السيارات على هاتف صاحب المشروع (القرار 104).
func test_no_shader_uses_instance_uniforms() -> void:
	var dir := "res://assets/shaders/"
	var checked := 0
	for file: String in DirAccess.get_files_at(dir):
		if not (file.ends_with(".gdshader") or file.ends_with(".gdshaderinc")):
			continue
		checked += 1
		for line: String in FileAccess.get_file_as_string(dir + file).split("\n"):
			var code := line.split("//")[0]
			assert_false(code.contains("instance uniform"), "%s: %s" % [file, line.strip_edges()])
	assert_gt(checked, 5)
	assert_eq(_grep_scripts("set_instance_shader_parameter"), [], "use VehicleModels.set_param or a material of its own")


func _grep_scripts(needle: String, dir: String = "res://scripts/") -> Array:
	var found: Array = []
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".gd") and FileAccess.get_file_as_string(dir + file).contains(needle):
			found.append(dir + file)
	for sub: String in DirAccess.get_directories_at(dir):
		found.append_array(_grep_scripts(needle, dir + sub + "/"))
	return found


func test_each_car_has_a_material_of_its_own() -> void:
	if not VehicleModels.has("sedan"):
		pending("vehicle models are not imported on this machine")
		return
	var red := VehicleModels.instance("sedan", Color.RED)
	var blue := VehicleModels.instance("sedan", Color.BLUE)
	autofree(red)
	autofree(blue)
	assert_ne(red.material_override, blue.material_override)
	VehicleModels.set_param(red, &"brake", 1.0)
	assert_eq(float((red.material_override as ShaderMaterial).get_shader_parameter("brake")), 1.0)
	assert_ne((blue.material_override as ShaderMaterial).get_shader_parameter("brake"), 1.0)
	assert_eq((red.material_override as ShaderMaterial).shader, (blue.material_override as ShaderMaterial).shader, "one compiled shader for all")
	assert_eq(VehicleModels.parked_material("sedan", Color.RED), VehicleModels.parked_material("sedan", Color.RED), "parked cars share")
