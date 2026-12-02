class_name Atmosphere
extends Node3D
## جوّ المشهد كله بحسب وقت اليوم والطقس: الشمس (أو القمر)، السماء المصوَّرة، الضباب، التوهج، والمطر.
## الأرقام في data/atmosphere.json. مقدار الليل يُبلَّغ لكل المظلّلات بالمتغير العام night_amount،
## فتضيء النوافذ والمصابيح وحدها. والسماء نفسها تُبلَّغ للمظلّلات نسخةً صغيرة (sky_view) تعكسها
## السيارات والزجاج والطريق المبتل.

const SKY_SHADER := "res://assets/shaders/sky.gdshader"
## صور السماء (النصف العلوي، من tools/make_photo_assets.py): <اسم>.jpg للعرض و <اسم>_small.png للانعكاس.
const SKY_DIR := "res://assets/textures/sky/"
const RAIN_SHADER := "res://assets/shaders/rain.gdshader"
const RAIN_STREAKS := 900
## الشمس على طبقة عرض خاصة بها، ونسخة منها بلا ظل على طبقة أخرى للمرايا (القرار 232): كل مرآة كانت
## تُعيد رسم خريطة ظل الشمس لنفسها، بقدر ما ترسم صورتها. كاميرا المشهد لا ترى نسخة المرايا،
## وكاميرا المرآة لا ترى الشمس ذات الظل. **أي كاميرا جديدة ترى العالم تأخذ SCENE_CAMERA_MASK**، وإلا أضاءتها شمسان.
const SUN_LAYER := 1 << 18
const MIRROR_SUN_LAYER := 1 << 19
const ALL_LAYERS := (1 << 20) - 1
const SCENE_CAMERA_MASK := ALL_LAYERS & ~MIRROR_SUN_LAYER
const MIRROR_CAMERA_MASK := ALL_LAYERS & ~SUN_LAYER

var sun := DirectionalLight3D.new()
## الشمس كما تراها المرايا: الاتجاه واللون والشدة نفسها، بلا ظل.
var mirror_sun := DirectionalLight3D.new()
var environment := Environment.new()
var time_id := ""
var weather_id := "clear"
var night := 0.0
## يضرب كثافة ضباب الوقت في الصحو، من مستوى الرسوم (fog_factor في perf_budget.json): مدى الرؤية الأقصر في المنخفض
## والمتوسط ينتهي في ضباب بقدر ما ينتهي فيه مدى العالي، فلا تظهر الأشياء فجأة من هواء صافٍ (القرار 256).
var fog_factor := 1.0

var _preset: Dictionary = {}
var _sky_material := ShaderMaterial.new()
## نسخة السماء التي تعكسها الأسطح اللامعة. تُحفظ هنا حتى لا تُحرَّر والمظلّلات تقرؤها.
var _sky_view: ImageTexture
var _shadows_wanted := true
var _glow_wanted := true
var _weather: Dictionary = {}
var _rain: MeshInstance3D


static func time_ids() -> Array:
	return ContentDB.get_doc("atmosphere").get("order", [])


static func default_time() -> String:
	return str(ContentDB.get_doc("atmosphere").get("default", "noon"))


static func weather_ids() -> Array:
	return ContentDB.get_doc("atmosphere").get("weather_order", ["clear"])


## سطح الطريق الذي يفرضه الطقس (اسم في physics.json)، أو نص فارغ.
func weather_surface() -> String:
	return str(_weather.get("surface", ""))


## مطر الآن؟
func is_raining() -> bool:
	return float(_weather.get("rain", 0.0)) > 0.0


## رؤية ضعيفة (مطر، غبار، ضباب، ليل): المدرّب يطلب الضوء الواطئ.
func low_visibility() -> bool:
	return is_night() or bool(_weather.get("low_visibility", false))


func _init() -> void:
	name = "Atmosphere"
	_sky_material.shader = load(SKY_SHADER)
	var sky := Sky.new()
	sky.sky_material = _sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	# ضوء المحيط من السماء نفسها: أزرق من فوق ودافئ من جهة الأرض، ومعه لون ثابت يملأ الظلال.
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_sky_contribution = 0.65
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_sky_affect = 0.0
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	environment.glow_hdr_threshold = 0.92
	environment.glow_bloom = 0.04
	environment.set_glow_level(1, 0.0)
	environment.set_glow_level(2, 1.0)
	environment.set_glow_level(3, 1.0)
	environment.set_glow_level(4, 0.6)
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	# الظل يغطي 44 متراً أمام الكاميرا. الانحياز العمودي (shadow_normal_bias) لكل وقت في الملف:
	# بقيمة 1.4 للجميع كانت ظلال السيارات والأعمدة تُمحى كلها في الظهر، فتبدو السيارات طافية فوق الطريق.
	sun.directional_shadow_max_distance = 44.0
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 0.7
	sun.shadow_blur = 1.2
	sun.layers = SUN_LAYER
	add_child(sun)
	mirror_sun.name = "MirrorSun"
	mirror_sun.layers = MIRROR_SUN_LAYER
	mirror_sun.shadow_enabled = false
	add_child(mirror_sun)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("night_amount", 0.0)
	RenderingServer.global_shader_parameter_set("wetness", 0.0)


func is_night() -> bool:
	return night > 0.5


## يطبّق وقتاً من الملف. اسم مجهول يعود إلى الوقت الافتراضي.
## weather: مفتاح في weather من الملف (clear, rain, dust, fog). المجهول يعود إلى الصحو.
func apply(id: String, weather: String = "clear") -> void:
	var doc := ContentDB.get_doc("atmosphere")
	var presets: Dictionary = doc.get("presets", {})
	if not presets.has(id):
		id = default_time()
	var all_weather: Dictionary = doc.get("weather", {})
	if not all_weather.has(weather):
		weather = "clear"
	time_id = id
	weather_id = weather
	_preset = presets.get(id, {})
	_weather = all_weather.get(weather, {})
	night = float(_preset.get("night", 0.0))
	RenderingServer.global_shader_parameter_set("night_amount", night)
	RenderingServer.global_shader_parameter_set("wetness", float(_weather.get("wetness", 0.0)))
	# الطقس يعدّل مظهر الوقت: معاملات تضرب، وألوان تُمزج بمقدارها. في الليل يبقى لون الطقس داكناً بقدر ظلمته.
	var dim := 1.0 - 0.82 * night
	var sky_tint := Color(str(_weather.get("sky_tint", "808080"))) * dim
	var sky_mix := float(_weather.get("sky_mix", 0.0))
	var fog_tint := Color(str(_weather.get("fog_color", "808080"))) * dim
	var fog_mix := float(_weather.get("fog_mix", 0.0))
	sun.rotation_degrees = Vector3(float(_preset.get("sun_pitch", -48.0)), float(_preset.get("sun_yaw", 38.0)), 0.0)
	sun.light_color = Color(str(_preset.get("sun_color", "fff3dc"))).lerp(
		Color(str(_weather.get("sun_tint", "ffffff"))), float(_weather.get("sun_tint_mix", 0.0)))
	sun.light_energy = float(_preset.get("sun_energy", 1.0)) * float(_weather.get("sun_factor", 1.0))
	sun.shadow_opacity = float(_preset.get("shadow_opacity", 0.6)) * float(_weather.get("shadow_factor", 1.0))
	sun.shadow_normal_bias = float(_preset.get("shadow_normal_bias", 0.7))
	mirror_sun.rotation = sun.rotation
	mirror_sun.light_color = sun.light_color
	mirror_sun.light_energy = sun.light_energy
	# السماء: صورة الوقت، أو صورة الطقس إن فرض واحدة (غيم المطر). تُدار حتى تقع شمسها على اتجاه الضوء.
	var sky_image := str(_weather.get("sky_image", _preset.get("sky_image", "noon")))
	var toward_sun := sun.transform.basis.z
	var turn := float(_preset.get("sky_sun_u", 0.6)) - atan2(toward_sun.x, -toward_sun.z) / TAU
	var sky_exposure := float(_preset.get("sky_exposure", 1.0)) * float(_weather.get("sky_exposure_factor", 1.0))
	_sky_material.set_shader_parameter("panorama", load(SKY_DIR + sky_image + ".jpg"))
	_sky_material.set_shader_parameter("turn", turn)
	_sky_material.set_shader_parameter("exposure", sky_exposure)
	_sky_material.set_shader_parameter("tint", sky_tint)
	_sky_material.set_shader_parameter("tint_mix", sky_mix)
	_sky_material.set_shader_parameter("ground_color", Color(str(_preset.get("sky_ground", "8f8672"))).lerp(sky_tint, sky_mix * 0.6))
	_sky_material.set_shader_parameter("sun_color", Color(str(_preset.get("sky_sun", "fff3dc"))))
	_sky_material.set_shader_parameter("sun_glare", float(_preset.get("sky_glare", 1.0)) * float(_weather.get("sky_glare_factor", 1.0)))
	_bake_sky_view(sky_image, turn, sky_exposure, sky_tint, sky_mix)
	environment.ambient_light_color = Color(str(_preset.get("ambient_color", "cfd9e6"))).lerp(sky_tint, sky_mix * 0.5)
	environment.ambient_light_energy = float(_preset.get("ambient_energy", 0.55)) * float(_weather.get("ambient_factor", 1.0))
	environment.fog_light_color = Color(str(_preset.get("fog_color", "cdd5d6"))).lerp(fog_tint, fog_mix)
	_apply_fog()
	# الضباب والغبار يحجبان السماء أيضاً، وإلا بدا الأفق صافياً فوق شارع مغبّش.
	environment.fog_sky_affect = clampf(sky_mix * 0.9, 0.0, 1.0)
	environment.tonemap_exposure = float(_preset.get("exposure", 1.0)) * float(_weather.get("exposure_factor", 1.0))
	environment.glow_intensity = float(_preset.get("glow", 0.4))
	_set_rain(float(_weather.get("rain", 0.0)))
	_apply_quality()


## نسخة السماء الصغيرة للانعكاسات: مُدارة مثل السماء، بتعريضها ولون طقسها، فلا يحسب المظلّل شيئاً من ذلك.
func _bake_sky_view(image_id: String, turn: float, exposure: float, tint: Color, tint_mix: float) -> void:
	var source := (load(SKY_DIR + image_id + "_small.png") as Texture2D).get_image()
	if source.is_compressed():
		source.decompress()
	var width := source.get_width()
	var height := source.get_height()
	var baked := Image.create(width, height, false, Image.FORMAT_RGB8)
	var tint_linear := tint.srgb_to_linear()
	for x in width:
		var from := posmod(roundi(x + turn * width), width)
		for y in height:
			var color := source.get_pixel(from, y).srgb_to_linear() * exposure
			color = color.lerp(tint_linear, tint_mix).linear_to_srgb()
			baked.set_pixel(x, y, Color(minf(color.r, 1.0), minf(color.g, 1.0), minf(color.b, 1.0)))
	_sky_view = ImageTexture.create_from_image(baked)
	RenderingServer.global_shader_parameter_set("sky_view", _sky_view.get_rid())


## خيوط المطر: شبكة واحدة تُبنى عند أول مطر، ثم تُخفى وتُظهر.
func _set_rain(amount: float) -> void:
	if amount <= 0.0:
		if _rain != null:
			_rain.visible = false
		return
	if _rain == null:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var random := RandomNumberGenerator.new()
		random.seed = 20261201
		var corners := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
		for i in RAIN_STREAKS:
			var seed_color := Color(random.randf(), random.randf(), random.randf())
			for corner: Vector2 in corners:
				tool.set_color(seed_color)
				tool.set_uv(corner)
				tool.add_vertex(Vector3.ZERO)
		var material := ShaderMaterial.new()
		material.shader = load(RAIN_SHADER)
		_rain = MeshInstance3D.new()
		_rain.name = "Rain"
		_rain.mesh = tool.commit()
		_rain.material_override = material
		_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# الرؤوس كلها في الأصل والمظلّل يضعها حول الكاميرا: لا تُحذف من المشهد أبداً.
		_rain.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
		add_child(_rain)
	_rain.visible = true
	(_rain.material_override as ShaderMaterial).set_shader_parameter("amount", amount)
	(_rain.material_override as ShaderMaterial).set_shader_parameter("tint", Color(0.78, 0.82, 0.88).lerp(Color(0.2, 0.22, 0.26), night * 0.7))


## الظلال والتوهج خياران للاعب: كلاهما يكلّف على الهواتف الضعيفة.
## shadow_distance: مدى ظل الشمس بالأمتار من مستوى الرسوم (صفر يبقيه كما هو).
## fog: معامل ضباب الصحو (fog_factor).
func set_quality(shadows: bool, glow: bool, shadow_distance: float = 0.0, fog: float = 1.0) -> void:
	_shadows_wanted = shadows
	_glow_wanted = glow
	if shadow_distance > 0.0:
		sun.directional_shadow_max_distance = shadow_distance
	fog_factor = maxf(fog, 0.0)
	_apply_fog()
	_apply_quality()


## ضباب الوقت مضروباً في معامل المستوى، أو ضباب الطقس إن كان أكثف (المطر والغبار والضباب يحجبون المدى أصلاً).
func _apply_fog() -> void:
	environment.fog_density = maxf(float(_preset.get("fog_density", 0.0045)) * fog_factor, float(_weather.get("fog_density", 0.0)))


## هل تُرسم ظلال حية الآن؟ (الليل بلا ظلال شمس.)
func shadows_active() -> bool:
	return _shadows_wanted and bool(_preset.get("shadows", true))


func _apply_quality() -> void:
	sun.shadow_enabled = shadows_active()
	environment.glow_enabled = _glow_wanted

