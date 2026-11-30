class_name Atmosphere
extends Node3D
## جوّ المشهد كله بحسب وقت اليوم: الشمس (أو القمر)، السماء، الغيوم، الضباب، التوهج.
## الأرقام في data/atmosphere.json. مقدار الليل يُبلَّغ لكل المظلّلات بالمتغير العام night_amount،
## فتضيء النوافذ والمصابيح وحدها.

const SKY_SHADER := "res://assets/shaders/sky.gdshader"
const CLOUD_SHADER := "res://assets/shaders/clouds.gdshader"
const CLOUD_HEIGHT := 420.0
const CLOUD_RADIUS := 4200.0

var sun := DirectionalLight3D.new()
var environment := Environment.new()
var time_id := ""
var night := 0.0

var _preset: Dictionary = {}
var _sky_material := ShaderMaterial.new()
var _cloud_material := ShaderMaterial.new()
var _clouds := MeshInstance3D.new()
var _shadows_wanted := true
var _glow_wanted := true


static func time_ids() -> Array:
	return ContentDB.get_doc("atmosphere").get("order", [])


static func default_time() -> String:
	return str(ContentDB.get_doc("atmosphere").get("default", "noon"))


func _init() -> void:
	name = "Atmosphere"
	_sky_material.shader = load(SKY_SHADER)
	var sky := Sky.new()
	sky.sky_material = _sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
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
	sun.directional_shadow_max_distance = 48.0
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.4
	add_child(sun)

	_cloud_material.shader = load(CLOUD_SHADER)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 5
	noise.fractal_gain = 0.55
	var texture := NoiseTexture2D.new()
	texture.width = 512
	texture.height = 512
	texture.seamless = true
	texture.generate_mipmaps = true
	texture.noise = noise
	_cloud_material.set_shader_parameter("noise_tex", texture)
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	_clouds.mesh = plane
	_clouds.material_override = _cloud_material
	_clouds.scale = Vector3(CLOUD_RADIUS, 1.0, CLOUD_RADIUS)
	_clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_clouds.extra_cull_margin = 16000.0
	_clouds.name = "Clouds"
	add_child(_clouds)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("night_amount", 0.0)


func is_night() -> bool:
	return night > 0.5


## يطبّق وقتاً من الملف. اسم مجهول يعود إلى الوقت الافتراضي.
func apply(id: String) -> void:
	var presets: Dictionary = ContentDB.get_doc("atmosphere").get("presets", {})
	if not presets.has(id):
		id = default_time()
	time_id = id
	_preset = presets.get(id, {})
	night = float(_preset.get("night", 0.0))
	RenderingServer.global_shader_parameter_set("night_amount", night)
	sun.rotation_degrees = Vector3(float(_preset.get("sun_pitch", -48.0)), float(_preset.get("sun_yaw", 38.0)), 0.0)
	sun.light_color = Color(str(_preset.get("sun_color", "fff3dc")))
	sun.light_energy = float(_preset.get("sun_energy", 1.0))
	sun.shadow_opacity = float(_preset.get("shadow_opacity", 0.6))
	_sky_material.set_shader_parameter("top_color", Color(str(_preset.get("sky_top", "3f7cc4"))))
	_sky_material.set_shader_parameter("horizon_color", Color(str(_preset.get("sky_horizon", "c9d6de"))))
	_sky_material.set_shader_parameter("ground_color", Color(str(_preset.get("sky_ground", "8f8672"))))
	_sky_material.set_shader_parameter("sun_color", Color(str(_preset.get("sky_sun", "fff3dc"))))
	_sky_material.set_shader_parameter("stars", float(_preset.get("stars", 0.0)))
	environment.ambient_light_color = Color(str(_preset.get("ambient_color", "cfd9e6")))
	environment.ambient_light_energy = float(_preset.get("ambient_energy", 0.55))
	environment.fog_light_color = Color(str(_preset.get("fog_color", "cdd5d6")))
	environment.fog_density = float(_preset.get("fog_density", 0.0045))
	environment.tonemap_exposure = float(_preset.get("exposure", 1.0))
	environment.glow_intensity = float(_preset.get("glow", 0.4))
	_cloud_material.set_shader_parameter("cloud_color", Color(str(_preset.get("cloud_color", "ffffff"))))
	_cloud_material.set_shader_parameter("cloud_shade", Color(str(_preset.get("cloud_shade", "b9c4d6"))))
	_cloud_material.set_shader_parameter("cover", float(_preset.get("cloud_cover", 0.35)))
	_cloud_material.set_shader_parameter("opacity", float(_preset.get("cloud_opacity", 0.9)))
	_apply_quality()


## الظلال والتوهج خياران للاعب: كلاهما يكلّف على الهواتف الضعيفة.
func set_quality(shadows: bool, glow: bool) -> void:
	_shadows_wanted = shadows
	_glow_wanted = glow
	_apply_quality()


## هل تُرسم ظلال حية الآن؟ (الليل بلا ظلال شمس.)
func shadows_active() -> bool:
	return _shadows_wanted and bool(_preset.get("shadows", true))


func _apply_quality() -> void:
	sun.shadow_enabled = shadows_active()
	environment.glow_enabled = _glow_wanted


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		_clouds.global_position = Vector3(camera.global_position.x, CLOUD_HEIGHT, camera.global_position.z)
