class_name DriveMeter
extends RefCounted
## عدّاد القيادة الواحدة: المسافة، الوقود المستهلك، المقاطع النظيفة، والفرملة والانطلاق العنيفان.
## منطق خالص: الجلسة تعطيه قراءة السيارة كل خطوة (advance)، والاقتصاد يحاسب عليه عند نهاية القيادة.
## أرقامه من data/economy.json (meter و rewards)، وكلها من تصميم اللعبة.

var distance_m := 0.0
var fuel_l := 0.0
## مقاطع كاملة قُطعت بلا مخالفة ولا ملاحظة ولا حادث: كل مقطع له مكافأة.
var clean_stretches := 0
var harsh_brakes := 0
var harsh_accels := 0
var seconds := 0.0

var _stretch_m := 500.0
var _sample_s := 0.25
var _brake_limit := 6.0
var _accel_limit := 3.2
var _pedal_min := 0.5
var _event_gap := 1.0

var _run_m := 0.0
var _last_odometer := -1.0
var _last_fuel := -1.0
var _last_faults := 0
var _window := 0.0
var _window_speed := 0.0
var _has_window := false
var _brake_seen := false
var _throttle_seen := false
var _quiet := 0.0


func _init(config: Dictionary = {}) -> void:
	var meter: Dictionary = config.get("meter", {})
	_stretch_m = maxf(float(config.get("rewards", {}).get("clean_stretch_m", _stretch_m)), 1.0)
	_sample_s = float(meter.get("sample_s", _sample_s))
	_brake_limit = float(meter.get("harsh_brake_ms2", _brake_limit))
	_accel_limit = float(meter.get("harsh_accel_ms2", _accel_limit))
	_pedal_min = float(meter.get("pedal_min", _pedal_min))
	_event_gap = float(meter.get("event_gap_s", _event_gap))


## قراءة خطوة: عدّاد المسافة والوقود الباقي من السيارة، سرعتها الأمامية، الدواستان،
## وعدد الأخطاء حتى الآن (مخالفات وملاحظات وحوادث). clean: هل تُحسب المقاطع النظيفة هنا (في الشارع فقط).
func advance(delta: float, odometer_m: float, tank_l: float, speed: float, throttle: float, brake: float, faults: int, clean: bool) -> void:
	seconds += delta
	# إعادة السيارة إلى البداية تصفّر عدّادها وتملأ خزانها: الفرق السالب ليس قيادة.
	var moved := maxf(odometer_m - _last_odometer, 0.0) if _last_odometer >= 0.0 else 0.0
	_last_odometer = odometer_m
	if _last_fuel >= 0.0:
		fuel_l += maxf(_last_fuel - tank_l, 0.0)
	_last_fuel = tank_l
	distance_m += moved
	if faults > _last_faults:
		_run_m = 0.0
	_last_faults = faults
	if clean:
		_run_m += moved
		while _run_m >= _stretch_m:
			_run_m -= _stretch_m
			clean_stretches += 1
	_sample(delta, speed, throttle, brake)


## التسارع يُقاس على نافذة قصيرة لا على خطوة واحدة: خطوة الفيزياء تهتزّ.
func _sample(delta: float, speed: float, throttle: float, brake: float) -> void:
	_quiet = maxf(_quiet - delta, 0.0)
	if not _has_window:
		_has_window = true
		_window_speed = speed
	_window += delta
	_brake_seen = _brake_seen or brake >= _pedal_min
	_throttle_seen = _throttle_seen or throttle >= _pedal_min
	if _window < _sample_s:
		return
	var change := (speed - _window_speed) / _window
	# الاصطدام يوقف السيارة بلا فرامل: لا يُحسب إلا ما فعلته الدواسة.
	if _quiet <= 0.0 and _brake_seen and _window_speed > 0.0 and -change >= _brake_limit:
		harsh_brakes += 1
		_quiet = _event_gap
	elif _quiet <= 0.0 and _throttle_seen and speed > 0.0 and change >= _accel_limit:
		harsh_accels += 1
		_quiet = _event_gap
	_window = 0.0
	_window_speed = speed
	_brake_seen = false
	_throttle_seen = false


## المتر الجاري في المقطع النظيف الحالي.
func run_m() -> float:
	return _run_m


## يبدأ قيادة جديدة: تُصفَّر الأعداد، وتبقى آخر قراءة للسيارة مرجعاً.
func reset() -> void:
	distance_m = 0.0
	fuel_l = 0.0
	clean_stretches = 0
	harsh_brakes = 0
	harsh_accels = 0
	seconds = 0.0
	_run_m = 0.0
	_last_faults = 0
	_last_odometer = -1.0
	_last_fuel = -1.0
	_has_window = false
	_window = 0.0
