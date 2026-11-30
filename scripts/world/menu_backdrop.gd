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
	atmosphere.apply(chosen if Atmosphere.time_ids().has(chosen) else Atmosphere.default_time())
	atmosphere.set_quality(bool(GameSettings.value("graphics/shadows")), bool(GameSettings.value("graphics/glow")))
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


func _process(delta: float) -> void:
	_angle += ORBIT_SPEED * delta
	_place()


func _place() -> void:
	var around := Vector3(sin(_angle), 0, cos(_angle)) * ORBIT_RADIUS
	camera.global_transform = Transform3D(Basis(), _focus + around + Vector3(0, ORBIT_HEIGHT + sin(_angle * 0.7) * 2.0, 0)) \
		.looking_at(_focus, Vector3.UP)
