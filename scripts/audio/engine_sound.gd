class_name EngineSound
extends RefCounted
## منطق خالص لصوت المحرك: أي حلقتين تُسمعان عند هذه الدورات، بأي وزن وأي حدّة، وبأي مستوى.
## الحلقات مسجَّلة مسبقاً عند ست سرعات (tools/make_audio.py، القرار 170). الحدّة تساوي
## الدورات ÷ دورات الحلقة، ولا تتجاوز max_shift (1.3) صعوداً ولا 1/1.3 هبوطاً: تمديد أكبر يُسمع صفيراً.
## المزج بين حلقتين متجاورتين متساوي القدرة (جيب وجيب تمام)، على مجال لا تخرج فيه أيٌّ منهما عن حدّها.

## الحلقة الحالية تحت الحد الأدنى لا تُسمع (السيارة مطفأة والمحرك يتوقف).
const SILENT_RPM := 120.0
const AUDIBLE_RPM := 500.0
## من أين يبدأ صوت «رفع القدم» (الأساس أخفت) ومتى يكتمل.
const OVERRUN_FROM_RPM := 1400.0
const OVERRUN_FULL_RPM := 2600.0
const LEVEL_TOP_RPM := 6000.0

var layer_rpm: PackedFloat32Array = []
var max_shift := 1.3
var levels: Dictionary = {}


func _init(doc: Dictionary = {}) -> void:
	var engine: Dictionary = doc.get("engine", {})
	max_shift = float(engine.get("max_shift", 1.3))
	for layer: Dictionary in engine.get("layers", []):
		layer_rpm.append(float(layer.get("rpm", 0.0)))
	levels = doc.get("levels", {})


func layer_count() -> int:
	return layer_rpm.size()


## حدّة الحلقة index عند هذه الدورات، محصورة في ±max_shift.
func pitch(index: int, rpm: float) -> float:
	return clampf(rpm / layer_rpm[index], 1.0 / max_shift, max_shift)


## وزن كل حلقة (0..1) عند هذه الدورات. حلقتان على الأكثر غير صفريتين، ومجموع مربعيهما 1.
func weights(rpm: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(layer_rpm.size())
	if layer_rpm.is_empty():
		return out
	if rpm <= layer_rpm[0]:
		out[0] = 1.0
		return out
	var last := layer_rpm.size() - 1
	if rpm >= layer_rpm[last]:
		out[last] = 1.0
		return out
	var low := 0
	while rpm >= layer_rpm[low + 1]:
		low += 1
	var a := log(layer_rpm[low])
	var b := log(layer_rpm[low + 1])
	# أوسع نصف مجال تبقى فيه الحلقتان ضمن حدّهما، ونترك منه عُشراً احتياطاً.
	var half := maxf((log(max_shift) - (b - a) * 0.5) * 0.9, 0.001)
	var middle := (a + b) * 0.5
	var t := clampf((log(rpm) - (middle - half)) / (2.0 * half), 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	out[low] = cos(t * PI * 0.5)
	out[low + 1] = sin(t * PI * 0.5)
	return out


## مستوى الأساس بالديسيبل عند الخرج: يعلو مع الدورات، ويخفت قليلاً حين يُرفع القدم والدورات عالية.
func base_level_db(rpm: float, load: float) -> float:
	var idle := float(levels.get("engine_idle_db", -20.0))
	var climb := float(levels.get("engine_rpm_gain_db", 8.0)) * _rpm_fraction(rpm)
	var overrun := float(levels.get("engine_overrun_db", -3.0)) * (1.0 - clampf(load * 3.0, 0.0, 1.0)) \
		* clampf((rpm - OVERRUN_FROM_RPM) / (OVERRUN_FULL_RPM - OVERRUN_FROM_RPM), 0.0, 1.0)
	return idle + climb + overrun


## مستوى طبقة الحِمل: تتبع الضغط على الوقود (صفر = لا تُسمع)، وتعلو مع الدورات مثل الأساس.
func load_level_db(rpm: float, load: float) -> float:
	var amount := pow(clampf(load, 0.0, 1.0), 0.8)
	return float(levels.get("engine_load_db", -21.0)) + float(levels.get("engine_rpm_gain_db", 8.0)) * _rpm_fraction(rpm) \
		+ linear_to_db(maxf(amount, 0.0001))


## مقدار الصوت كله (0..1) من الدورات: المحرك يخفت حين يتوقف دورانه.
static func spin_gain(rpm: float) -> float:
	return smoothstep(SILENT_RPM, AUDIBLE_RPM, rpm)


func _rpm_fraction(rpm: float) -> float:
	var idle := layer_rpm[0] if not layer_rpm.is_empty() else 800.0
	return clampf(log(maxf(rpm, idle) / idle) / log(LEVEL_TOP_RPM / idle), 0.0, 1.0)
