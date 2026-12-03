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
	# منظور القيادة المحفوظ (CameraRig.MODE_IDS، القرار 370).
	"camera/view": "chase",
	"graphics/mirrors": 3,
	"graphics/resolution_scale": 1.0,
	"graphics/shadows": true,
	"graphics/glow": true,
	"graphics/auto_quality": true,
	# مستوى الرسوم: low أو medium أو high (القرار 230). غيابه يعني ما يختاره الجهاز (default_quality).
	"graphics/quality": "",
	"graphics/time_of_day": "",
	"graphics/weather": "",
	"game/map": "training_yard",
	"game/vehicle": "",
	"game/surface": "",
	# مستوى الموسيقى والمؤثرات (مقدار خطي من AudioMix.VOLUME_LEVELS؛ 0 صامت).
	"audio/music": 1.0,
	"audio/effects": 1.0,
}


var _device_logged := false


## الخيارات التي يخفّفها حارس الأداء. تغيير اللاعب لأحدها بيده يوقف الحارس (driving_hud).
const QUALITY_KEYS: PackedStringArray = ["graphics/mirrors", "graphics/resolution_scale", "graphics/shadows", "graphics/glow"]
## مستويات الرسوم من الأخف إلى الأثقل. أرقامها في data/perf_budget.json تحت quality.presets.
const QUALITY_LEVELS: PackedStringArray = ["low", "medium", "high"]
const QUALITY_SETTING := "graphics/quality"
## ما يظهر للاعب حين غيّر خياراً بيده بعد اختيار المستوى.
const QUALITY_CUSTOM := "custom"


func value(key: String) -> Variant:
	var fallback: Variant = DEFAULTS.get(key)
	if QUALITY_KEYS.has(key):
		# ما لم يختره اللاعب بيده يأتي من مستوى الرسوم.
		fallback = preset_value(key, quality())
	return SaveSystem.get_setting(key, fallback)


## مستوى الرسوم الأساس (low أو medium أو high): المحفوظ، وإلا ما يناسب الجهاز.
func quality() -> String:
	var chosen := str(SaveSystem.get_setting(QUALITY_SETTING, ""))
	return chosen if QUALITY_LEVELS.has(chosen) else default_quality()


## ما يعرضه زر «جودة الرسوم»: المستوى، أو «مخصصة» إن غيّر اللاعب (أو حارس الأداء) أحد خياراته.
func quality_label() -> String:
	var level := quality()
	for key: String in QUALITY_KEYS:
		var current: Variant = SaveSystem.get_setting(key)
		if current != null and not _same(current, preset_value(key, level)):
			return QUALITY_CUSTOM
	return level


## أرقام مستوى من perf_budget.json.
func preset(level: String = "") -> Dictionary:
	var presets: Dictionary = ContentDB.get_doc("perf_budget").get("quality", {}).get("presets", {})
	return presets.get(level if not level.is_empty() else quality(), presets.get("high", {}))


## خيار مخفي من المستوى الحالي (مدى الرؤية، عدد المركبات، تحديث المرايا...).
func detail(name: String, fallback: Variant = null) -> Variant:
	return preset().get(name, fallback)


## قيمة أحد خيارات QUALITY_KEYS في مستوى.
func preset_value(key: String, level: String) -> Variant:
	var data := preset(level)
	match key:
		"graphics/mirrors":
			return int(data.get("mirrors", 3))
		"graphics/shadows":
			return bool(data.get("shadows", true))
		"graphics/glow":
			return bool(data.get("glow", true))
		"graphics/resolution_scale":
			return default_resolution_scale(float(data.get("max_3d_height_px", 0.0)))
	return DEFAULTS.get(key)


## يختار مستوى: يحفظه ويضع خياراته الظاهرة على قيمه. حارس الأداء يبقى كما هو فوقه.
func apply_preset(level: String) -> void:
	if not QUALITY_LEVELS.has(level):
		return
	SaveSystem.set_setting(QUALITY_SETTING, level)
	for key: String in QUALITY_KEYS:
		SaveSystem.set_setting(key, preset_value(key, level))
	changed.emit(QUALITY_SETTING)


## زر «جودة الرسوم»: المستوى التالي. من «مخصصة» يعود إلى مستواه الأساس أولاً.
func cycle_quality() -> String:
	var level := quality()
	if quality_label() != QUALITY_CUSTOM:
		level = QUALITY_LEVELS[(QUALITY_LEVELS.find(level) + 1) % QUALITY_LEVELS.size()]
	apply_preset(level)
	return level


## المستوى الذي يناسب الجهاز: ذاكرة 3GB فما دون منخفض، والمتوسط حتى 6GB أو لمعالج بأنوية قليلة.
## على الحاسوب (والاختبارات) عالٍ. الحدود في perf_budget.json تحت quality.device.
func default_quality() -> String:
	var memory := float(OS.get_memory_info().get("physical", -1))
	var memory_gb := memory / 1073741824.0 if memory > 0.0 else -1.0
	var level := quality_for_device(memory_gb, OS.get_processor_count()) if OS.has_feature("mobile") else "high"
	if not _device_logged:
		# مرة في كل تشغيل لم يختر فيه اللاعب مستوى بعد (أول تشغيل): سجل هاتف صاحب المشروع يقول ماذا اختار الجهاز.
		_device_logged = true
		print("GameSettings: device quality level %s (%.1f GB RAM, %d cores, mobile %s)" % [level, memory_gb, OS.get_processor_count(), OS.has_feature("mobile")])
	return level


## memory_gb سالب إن لم يُعرف.
func quality_for_device(memory_gb: float, cores: int) -> String:
	var device: Dictionary = ContentDB.get_doc("perf_budget").get("quality", {}).get("device", {})
	if memory_gb < 0.0:
		return str(device.get("unknown", "medium"))
	if memory_gb <= float(device.get("low_max_ram_gb", 3.0)):
		return "low"
	if memory_gb <= float(device.get("medium_max_ram_gb", 6.0)) or cores < int(device.get("high_min_cores", 8)):
		return "medium"
	return "high"


func _same(a: Variant, b: Variant) -> bool:
	if a is bool or b is bool:
		return bool(a) == bool(b)
	return absf(float(a) - float(b)) < 0.001


## دقة العرض الافتراضية على الهاتف: أعلى خيار يُبقي ارتفاع الصورة ثلاثية الأبعاد ضمن الحد.
## شاشات الهواتف أدقّ مما تحتمله بطاقاتها: هاتف صاحب المشروع (1100 بكسل) نزل إلى 25 إطاراً بالدقة الكاملة.
## على الحاسوب الدقة كاملة: النافذة تُختار بيد صاحبها.
func default_resolution_scale(limit_px: float = 0.0) -> float:
	if not OS.has_feature("mobile"):
		return 1.0
	var window := DisplayServer.window_get_size()
	return scale_for_height(mini(window.x, window.y), limit_px)


func scale_for_height(height_px: int, limit_px: float = 0.0) -> float:
	var limit := limit_px if limit_px > 0.0 else float(ContentDB.get_doc("perf_budget").get("governor", {}).get("default_3d_height_px", 900))
	for scale: float in RESOLUTION_SCALES:
		if height_px * scale <= limit:
			return scale
	return RESOLUTION_SCALES[RESOLUTION_SCALES.size() - 1]


## خيارات العرض على نافذة: الدقة ومستويات التفصيل من مستوى الرسوم، وبلا تنعيم حواف
## (MSAA يضاعف كلفة كل بكسل على بطاقة هاتف ضعيف، ولا خيار له في اللعبة).
func apply_viewport(viewport: Viewport) -> void:
	viewport.scaling_3d_scale = float(value("graphics/resolution_scale"))
	viewport.mesh_lod_threshold = float(detail("lod_threshold_px", 3.0))
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED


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
