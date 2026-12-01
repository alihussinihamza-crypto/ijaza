class_name MenuBackdrop
extends Node3D
## مشهد حيّ خلف القائمة الرئيسية: الحي السكني نفسه بمروره ومشاته، وكاميرا تدور ببطء فوق التقاطع.
## لا سيارة لاعب ولا محاسبة: للعرض فقط.

const MAP_ID := "residential"
const ORBIT_RADIUS := 30.0
const ORBIT_HEIGHT := 10.5
const ORBIT_SPEED := 0.035

var map := RoadMap.new()
var atmosphere := Atmosphere.new()
var camera := Camera3D.new()

var _angle := 0.9
var _focus := Vector3.ZERO


func _ready() -> void:
	name = "MenuBackdrop"
	add_child(atmosphere)
	var chosen := str(GameSettings.value("graphics/time_of_day"))
	var weather := str(GameSettings.value("graphics/weather"))
	atmosphere.apply(chosen if Atmosphere.time_ids().has(chosen) else Atmosphere.default_time(),
		weather if Atmosphere.weather_ids().has(weather) else "clear")
	_apply_quality()
	GameSettings.changed.connect(func(_key: String) -> void: _apply_quality())
	# القائمة تُرسم بخيارات الرسوم نفسها، ويخفّفها حارس الأداء إن ثقلت على الهاتف.
	add_child(QualityGovernor.new())
	add_child(map)
	map.setup(ContentDB.get_doc(MAP_ID))
	map.set_night(atmosphere.night)
	# تقاطع الإشارة على الشارع الرئيسي: أكثر مواضع الخريطة حركة.
	for junction: RoadJunction in map.network.junctions:
		if junction.lights != null:
			_focus = Vector3(junction.center.x, 1.5, junction.center.y)
	camera.fov = 52.0
	camera.far = 5000.0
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
	get_viewport().mesh_lod_threshold = DrivingSession.MESH_LOD_PIXELS
	get_viewport().scaling_3d_scale = float(GameSettings.value("graphics/resolution_scale"))
	atmosphere.set_quality(bool(GameSettings.value("graphics/shadows")), bool(GameSettings.value("graphics/glow")))


func _process(delta: float) -> void:
	_angle += ORBIT_SPEED * delta
	_place()


func _place() -> void:
	var around := Vector3(sin(_angle), 0, cos(_angle)) * ORBIT_RADIUS
	camera.global_transform = Transform3D(Basis(), _focus + around + Vector3(0, ORBIT_HEIGHT + sin(_angle * 0.7) * 2.0, 0)) \
		.looking_at(_focus, Vector3.UP)
