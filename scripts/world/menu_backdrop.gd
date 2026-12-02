class_name MenuBackdrop
extends Node3D
## مشهد حيّ خلف القائمة الرئيسية: النجف الأشرف بمرورها ومشاتها، وكاميرا تدور ببطء حول الحرم العلوي
## (القرار 210). في خريطة بلا معلم تدور فوق تقاطع الإشارة.
## لا سيارة لاعب ولا محاسبة: للعرض فقط.

const MAP_ID := "najaf"
const ORBIT_RADIUS := 30.0
const ORBIT_HEIGHT := 10.5
## حول المعلم: أبعد وأعلى، فتُرى القبة والمئذنتان فوق سور الصحن وسطوح المدينة القديمة.
const LANDMARK_RADIUS := 125.0
const LANDMARK_HEIGHT := 6.0
const ORBIT_SPEED := 0.035

var map := RoadMap.new()
var atmosphere := Atmosphere.new()
var camera := Camera3D.new()

var _angle := 0.9
var _focus := Vector3.ZERO
var _radius := ORBIT_RADIUS
var _height := ORBIT_HEIGHT
var _aside := 0.0


func _ready() -> void:
	name = "MenuBackdrop"
	add_child(atmosphere)
	var chosen := str(GameSettings.value("graphics/time_of_day"))
	var weather := str(GameSettings.value("graphics/weather"))
	atmosphere.apply(chosen if Atmosphere.time_ids().has(chosen) else Atmosphere.default_time(),
		weather if Atmosphere.weather_ids().has(weather) else "clear")
	_apply_quality()
	GameSettings.changed.connect(func(key: String) -> void:
		if key.begins_with("graphics/"):
			_apply_quality())
	# القائمة تُرسم بخيارات الرسوم نفسها، ويخفّفها حارس الأداء إن ثقلت على الهاتف.
	var governor := QualityGovernor.new()
	governor.has_mirrors = false
	add_child(governor)
	# نسخة خفيفة من الخريطة (القرار 231): لا يُبنى ما لا يُرى من مدار الكاميرا ولا ما لا يلمسه أحد.
	map.backdrop = true
	add_child(map)
	map.setup(ContentDB.get_doc(MAP_ID))
	map.set_night(atmosphere.night)
	# تقاطع الإشارة على الشارع الرئيسي: أكثر مواضع الخريطة حركة.
	for junction: RoadJunction in map.network.junctions:
		if junction.lights != null:
			_focus = Vector3(junction.center.x, 1.5, junction.center.y)
	var landmark: Dictionary = map.layout.get("landmark", {})
	if landmark.has("cells"):
		var first: Vector2 = map.network.cell_center(Vector2i(int(landmark.cells[0][0]), int(landmark.cells[0][1])))
		var last: Vector2 = map.network.cell_center(Vector2i(int(landmark.cells[1][0]), int(landmark.cells[1][1])))
		var dome := (first + last) * 0.5 + NajafDistrict.from_east_north(landmark.get("dome", {}).get("offset", [0, 0]))
		_focus = Vector3(dome.x, 20.0, dome.y)
		_radius = LANDMARK_RADIUS
		_height = LANDMARK_HEIGHT
		_aside = LANDMARK_RADIUS * 0.22
		_angle = PI
	camera.fov = 52.0
	camera.far = 5000.0
	camera.cull_mask = Atmosphere.SCENE_CAMERA_MASK
	add_child(camera)
	camera.make_current()
	_place()


## يوقف المشهد ورسمه حين تغطيه شاشة كاملة (الأكاديمية): لا يُرسم ما لا يُرى، والهاتف لا يسخن على درس يُقرأ.
func set_live(live: bool) -> void:
	if visible == live:
		return
	visible = live
	process_mode = Node.PROCESS_MODE_INHERIT if live else Node.PROCESS_MODE_DISABLED
	get_viewport().disable_3d = not live


func _exit_tree() -> void:
	# مشهد القيادة يرث نافذة العرض نفسها.
	get_viewport().disable_3d = false


func _apply_quality() -> void:
	GameSettings.apply_viewport(get_viewport())
	atmosphere.set_quality(bool(GameSettings.value("graphics/shadows")), bool(GameSettings.value("graphics/glow")),
		float(GameSettings.detail("shadow_distance_m", 0.0)), float(GameSettings.detail("fog_factor", 1.0)))
	if map.is_inside_tree():
		map.apply_view_ranges(float(GameSettings.detail("range_scale", 1.0)))


func _process(delta: float) -> void:
	_angle += ORBIT_SPEED * delta
	_place()


func _place() -> void:
	var around := Vector3(sin(_angle), 0, cos(_angle)) * _radius
	var eye := Transform3D(Basis(), _focus + around + Vector3(0, _height + sin(_angle * 0.7) * 2.0, 0)).looking_at(_focus, Vector3.UP)
	# المعلم في يمين الشاشة: أزرار القائمة على يسارها.
	camera.global_transform = eye.looking_at(_focus - eye.basis.x * _aside, Vector3.UP)
