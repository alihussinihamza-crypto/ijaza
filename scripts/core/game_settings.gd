extends Node
## إعدادات اللاعب: التحكم والرسوم والسيارة المختارة. تُحفظ عبر SaveSystem.

signal changed(key: String)

const STEERING_MODES: PackedStringArray = ["wheel", "tilt", "buttons"]
const SENSITIVITY_LEVELS: Array[float] = [0.75, 1.0, 1.35]
const MIRROR_COUNTS: Array[int] = [3, 1, 0]
const RESOLUTION_SCALES: Array[float] = [1.0, 0.75, 0.6]

const DEFAULTS := {
	"controls/steering_mode": "wheel",
	"controls/sensitivity": 1.0,
	"controls/left_handed": false,
	"controls/vibration": true,
	"graphics/mirrors": 3,
	"graphics/resolution_scale": 1.0,
	"graphics/shadows": true,
	"graphics/glow": true,
	"graphics/time_of_day": "",
	"game/map": "training_yard",
	"game/vehicle": "",
	"game/surface": "",
}


func value(key: String) -> Variant:
	return SaveSystem.get_setting(key, DEFAULTS.get(key))


func set_value(key: String, new_value: Variant) -> void:
	SaveSystem.set_setting(key, new_value)
	changed.emit(key)


## ينتقل إلى الخيار التالي في قائمة خيارات، ويعيد القيمة الجديدة.
func cycle(key: String, options: Array) -> Variant:
	var index := options.find(value(key))
	var next: Variant = options[(index + 1) % options.size()]
	set_value(key, next)
	return next


func map_id() -> String:
	var chosen := str(value("game/map"))
	return chosen if ContentDB.FILES.has(chosen) and not ContentDB.get_doc(chosen).is_empty() else "training_yard"


func vehicle_id() -> String:
	var chosen := str(value("game/vehicle"))
	if ContentDB.find_record("vehicles", chosen).is_empty():
		chosen = str(ContentDB.get_doc("vehicles").get("default_vehicle", ""))
	return chosen


func surface_id(map_default: String) -> String:
	var chosen := str(value("game/surface"))
	var surfaces: Dictionary = ContentDB.get_doc("physics").get("surfaces", {})
	return chosen if surfaces.has(chosen) else map_default


func vibrate(milliseconds: int) -> void:
	if value("controls/vibration"):
		Input.vibrate_handheld(milliseconds)
