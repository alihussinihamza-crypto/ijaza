extends GutTest
## حارس الأداء ودقة العرض الافتراضية، وقاعدة «لا متغيرات نسخة في المظلّلات».

const KEYS: PackedStringArray = [
	"graphics/mirrors", "graphics/resolution_scale", "graphics/shadows", "graphics/glow", "graphics/auto_quality",
	"graphics/quality",
]
const CONFIG := {
	"min_fps": 29, "warmup_s": 1.0, "window_s": 2.0, "settle_s": 1.0, "ignore_frame_over_s": 0.25, "after_player_change_s": 4.0,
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


## اللاعب اختار مستوى: الثواني التالية تترجم المظلّلات بإطارات بطيئة. كان الحارس يقيسها فيخفّف التوهج فوق اختياره
## للتو، ويصير الزر «مخصصة» (القرار 253).
func test_a_level_just_chosen_is_not_undone_by_shader_compile_hitches() -> void:
	GameSettings.apply_preset("medium")
	var governor := _governor()
	_run(governor, 60.0, 5.0)
	# زر «جودة الرسوم»: من المتوسط إلى العالي.
	assert_eq(GameSettings.cycle_quality(), "high")
	assert_true(GameSettings.value("graphics/glow"))
	var lowered: Array = []
	# ثانيتان ونصف من إطارات بطيئة (أقصر من حد الإطار المُهمَل)، ثم لعب سلس.
	for i in 20:
		var key := governor.observe(0.12)
		if key != "":
			lowered.append(key)
	lowered.append_array(_run(governor, 60.0, 10.0))
	assert_eq(lowered, [], "the hitches after a change are not slow play")
	assert_eq(GameSettings.quality_label(), "high", "the button still shows the level the player chose")
	# والبطء الحقيقي بعد أن يهدأ التغيير ما زال يُخفَّف.
	assert_eq(_run(governor, 25.0, 4.5), ["graphics/glow"])


## خلف القائمة لا مرايا: خطوة المرايا لا تخفّف شيئاً هناك (القرار 253).
func test_without_mirrors_the_mirror_step_is_skipped() -> void:
	var governor := _governor()
	governor.has_mirrors = false
	var lowered := _run(governor, 20.0, 60.0)
	assert_false(lowered.has("graphics/mirrors"), str(lowered))
	assert_eq(int(GameSettings.value("graphics/mirrors")), 3)
	assert_true(governor.next_step().is_empty())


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


func test_device_picks_a_quality_level() -> void:
	assert_eq(GameSettings.quality_for_device(2.0, 8), "low", "the reference phone: 2 GB")
	assert_eq(GameSettings.quality_for_device(3.0, 8), "low")
	assert_eq(GameSettings.quality_for_device(4.0, 8), "medium")
	assert_eq(GameSettings.quality_for_device(8.0, 4), "medium", "few cores")
	assert_eq(GameSettings.quality_for_device(8.0, 8), "high")
	assert_eq(GameSettings.quality_for_device(-1.0, 8), "medium", "unknown memory")
	assert_eq(GameSettings.default_quality(), "high", "a computer (and the tests) is high")


func test_high_is_what_0_9_0_did() -> void:
	var high := GameSettings.preset("high")
	assert_eq(int(high.mirror_interval), 1)
	assert_eq(float(high.range_scale), 1.0)
	assert_eq(float(high.traffic_share), 1.0)
	assert_eq(float(high.pedestrian_share), 1.0)
	assert_eq(float(high.lod_threshold_px), 3.0)
	assert_true(high.shadows and high.glow)
	assert_eq(int(high.mirrors), 3)
	# 0.9.0 capped the 3D image at governor.default_3d_height_px on a phone (decision 250).
	var governor: Dictionary = ContentDB.get_doc("perf_budget").governor
	assert_eq(float(high.max_3d_height_px), float(governor.default_3d_height_px))
	assert_eq(GameSettings.scale_for_height(1100, float(high.max_3d_height_px)), GameSettings.scale_for_height(1100), "the owner's phone draws at 75% as on 0.9.0")


func test_each_level_is_lighter_than_the_next() -> void:
	var low := GameSettings.preset("low")
	var medium := GameSettings.preset("medium")
	var high := GameSettings.preset("high")
	for key: String in ["max_3d_height_px", "range_scale", "traffic_share", "pedestrian_share", "shadow_distance_m"]:
		assert_lt(float(low[key]), float(medium[key]), key)
		assert_lte(float(medium[key]), float(high[key]), key)
	for key: String in ["mirror_interval", "lod_threshold_px"]:
		assert_gt(float(low[key]), float(medium[key]), key)
		assert_gte(float(medium[key]), float(high[key]), key)
	assert_false(low.shadows, "no live shadows on low")
	assert_false(low.glow)


func test_choosing_a_level_sets_the_visible_options_and_a_change_makes_it_custom() -> void:
	for key: String in GameSettings.QUALITY_KEYS:
		SaveSystem.set_setting(key, null)
	GameSettings.apply_preset("low")
	assert_eq(GameSettings.quality(), "low")
	assert_eq(GameSettings.quality_label(), "low")
	assert_false(GameSettings.value("graphics/shadows"))
	assert_false(GameSettings.value("graphics/glow"))
	assert_eq(int(GameSettings.value("graphics/mirrors")), 1)
	assert_eq(int(GameSettings.detail("mirror_interval")), 3, "the hidden options follow the level")
	GameSettings.set_value("graphics/shadows", true)
	assert_eq(GameSettings.quality_label(), GameSettings.QUALITY_CUSTOM)
	assert_eq(DrivingHud.quality_key(GameSettings.quality_label()), "QUALITY_CUSTOM")
	assert_eq(GameSettings.cycle_quality(), "low", "from custom the button goes back to its level first")
	assert_false(GameSettings.value("graphics/shadows"))
	assert_eq(GameSettings.cycle_quality(), "medium")
	assert_eq(GameSettings.cycle_quality(), "high")
	assert_eq(GameSettings.cycle_quality(), "low")
	for key: String in ["SETTING_QUALITY", "QUALITY_CUSTOM", "LEVEL_LOW", "LEVEL_MEDIUM", "LEVEL_HIGH", "MENU_SETTINGS"]:
		assert_ne(tr(key), key, key + " is translated")


func test_an_unchosen_level_comes_from_the_device_without_saving_anything() -> void:
	for key: String in KEYS:
		SaveSystem.set_setting(key, null)
	assert_eq(GameSettings.quality(), "high")
	assert_eq(GameSettings.quality_label(), "high")
	assert_true(GameSettings.value("graphics/glow"))
	assert_eq(int(GameSettings.value("graphics/mirrors")), 3)
	assert_null(SaveSystem.get_setting("graphics/quality"))


func test_map_counts_follow_the_level_but_never_reach_zero() -> void:
	assert_eq(RoadMap.scaled_count(18, 1.0), 18)
	assert_eq(RoadMap.scaled_count(18, 0.5), 9)
	assert_eq(RoadMap.scaled_count(1, 0.5), 1)
	assert_eq(RoadMap.scaled_count(0, 0.5), 0, "a map without pedestrians keeps none")


func test_mirrors_redraw_every_nth_frame() -> void:
	var car := PlayerCar.create(ContentDB.find_record("vehicles", str(ContentDB.get_doc("vehicles").get("default_vehicle", ""))))
	add_child_autofree(car)
	var mirrors := MirrorSystem.new()
	add_child_autofree(mirrors)
	mirrors.setup(car)
	mirrors.set_process(false)
	mirrors.frame_interval = 3
	var updates := 0
	for i in 9:
		mirrors._process(0.016)
		for mirror: MirrorSystem.Mirror in mirrors._viewports:
			var viewport: SubViewport = mirrors._viewports[mirror]
			if viewport.render_target_update_mode == SubViewport.UPDATE_ONCE:
				updates += 1
				viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	assert_eq(updates, 3, "one mirror every third frame")
	for mirror: MirrorSystem.Mirror in mirrors._cameras:
		assert_eq((mirrors._cameras[mirror] as Camera3D).cull_mask, Atmosphere.MIRROR_CAMERA_MASK)


## المرايا كانت ترسم خريطة ظل الشمس من جديد لكل مرآة (القرار 232): ترى شمساً بلا ظل، وكاميرا المشهد لا تراها.
func test_mirrors_see_a_sun_without_shadows_and_the_scene_sees_one_sun() -> void:
	var atmosphere := Atmosphere.new()
	add_child_autofree(atmosphere)
	atmosphere.apply("noon")
	assert_false(atmosphere.mirror_sun.shadow_enabled)
	assert_true(atmosphere.mirror_sun.global_basis.z.is_equal_approx(atmosphere.sun.global_basis.z), "same direction")
	assert_eq(atmosphere.mirror_sun.light_energy, atmosphere.sun.light_energy)
	assert_eq(Atmosphere.SCENE_CAMERA_MASK & atmosphere.mirror_sun.layers, 0, "the scene camera does not see the mirror sun")
	assert_ne(Atmosphere.SCENE_CAMERA_MASK & atmosphere.sun.layers, 0)
	assert_eq(Atmosphere.MIRROR_CAMERA_MASK & atmosphere.sun.layers, 0, "a mirror does not see the shadowed sun")
	assert_ne(Atmosphere.MIRROR_CAMERA_MASK & atmosphere.mirror_sun.layers, 0)
	assert_ne(Atmosphere.SCENE_CAMERA_MASK & 1, 0, "the world itself (layer 1) is seen by both")
	assert_ne(Atmosphere.MIRROR_CAMERA_MASK & 1, 0)


## ضباب الصحو الخفيف ومدى المنخفض والمتوسط الأقصر كانا يُظهران الأشياء فجأة من هواء صافٍ (القرار 256):
## عند حد مدى كل مستوى يجب أن يكون ما يُرى من خلال الضباب (exp(-كثافة × مسافة)) بقدر ما يُرى عند حد مدى العالي أو أقل.
func test_each_level_hides_its_range_edge_in_as_much_fog_as_high() -> void:
	var atmosphere := Atmosphere.new()
	add_child_autofree(atmosphere)
	var doc := ContentDB.get_doc("atmosphere")
	for time: String in Atmosphere.time_ids():
		var through := {}
		for level: String in GameSettings.QUALITY_LEVELS:
			var data := GameSettings.preset(level)
			atmosphere.set_quality(bool(data.shadows), bool(data.glow), float(data.shadow_distance_m), float(data.get("fog_factor", 1.0)))
			atmosphere.apply(time, "clear")
			var density := atmosphere.environment.fog_density
			if level == "high":
				assert_almost_eq(density, float(doc.presets[time].fog_density), 0.000001, "high keeps the fog of 0.9.0: " + time)
			for full: float in [RoadMap.DETAIL_RANGE, RoadMap.FOLIAGE_RANGE, TrafficView.VISIBLE_RANGE]:
				through["%s %d" % [level, full]] = exp(-density * full * float(data.range_scale))
		for level: String in ["low", "medium"]:
			for full: float in [RoadMap.DETAIL_RANGE, RoadMap.FOLIAGE_RANGE, TrafficView.VISIBLE_RANGE]:
				assert_lte(float(through["%s %d" % [level, full]]), float(through["high %d" % full]) + 0.000001,
					"%s at %s: the edge of %.0f m is as hidden as on high" % [level, time, full])
	# الطقس الكثيف يبقى كما هو: ضبابه أكثف من أي معامل.
	var low := GameSettings.preset("low")
	atmosphere.set_quality(false, false, 30.0, float(low.fog_factor))
	atmosphere.apply("noon", "fog")
	assert_almost_eq(atmosphere.environment.fog_density, float(doc.weather.fog.fog_density), 0.000001)


## خامات المجسّمات مضغوطة للبطاقة بمستويات تصغير (القرار 233)، والسيارات بـ Basis Universal. ألفا خامة السيارة قناع الطلاء لا شفافية:
## «إصلاح حافة الألفا» كان يملأ ما تحت القناع بلون جاره، فصارت مصابيح الشاحنة بيضاء.
func test_model_textures_are_compressed_for_the_card_with_mipmaps() -> void:
	var files: Array = ["res://assets/textures/foliage/foliage.png"]
	for name: String in ["asphalt", "brick", "brick_color", "paver", "ground", "plaster", "shutter"]:
		files.append("res://assets/textures/world/%s.png" % name)
	for file: String in DirAccess.get_files_at("res://assets/vehicles/"):
		if file.ends_with(".png"):
			files.append("res://assets/vehicles/" + file)
	for person: String in DirAccess.get_directories_at("res://assets/people/"):
		for file: String in DirAccess.get_files_at("res://assets/people/%s/" % person):
			if file.ends_with(".png"):
				files.append("res://assets/people/%s/%s" % [person, file])
	assert_gt(files.size(), 30)
	for file: String in files:
		var config := ConfigFile.new()
		assert_eq(config.load(file + ".import"), OK, file)
		# 2 = مضغوطة للبطاقة (ETC2)، 4 = Basis Universal (تُحوَّل إلى ETC2 عند التحميل؛ ملفها أصغر لخامات السيارات).
		var wanted := 4 if file.contains("/vehicles/") else 2
		assert_eq(int(config.get_value("params", "compress/mode", -1)), wanted, file + " is compressed for the card")
		assert_true(bool(config.get_value("params", "mipmaps/generate", false)), file + " has mipmaps")
		if file.contains("/vehicles/"):
			assert_false(bool(config.get_value("params", "process/fix_alpha_border", true)), file + ": alpha is the paint mask")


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
