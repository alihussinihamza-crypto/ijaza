class_name Drivetrain
extends RefCounted
## المحرك وناقل الحركة: منطق خالص بلا فيزياء، ليُختبَر وحده.
## يأخذ دواسة الوقود والقابض وسرعة السيارة، ويعطي قوة الدفع عند العجلات وقوة كبح المحرك.
## يدعم ناقلاً أوتوماتيكاً (P-R-N-D) وناقلاً يدوياً بقابض ينطفئ معه المحرك عند سوء الاستخدام.

enum Selector { PARK, REVERSE, NEUTRAL, DRIVE }

const MANUAL_REVERSE := -1
const MANUAL_NEUTRAL := 0

const RPM_PER_RAD_S := 9.549297
const FREE_REV_FRACTION := 0.85
const FREE_REV_RESPONSE := 5.0
const ENGINE_OFF_SPIN_DOWN := 3000.0

## الناقل الأوتوماتيك
const CREEP_FADE_SPEED := 2.0
const CONVERTER_STALL_RPM := 1700.0
const CONVERTER_MULTIPLICATION := 0.8
const SHIFT_DWELL_S := 0.7
const UPSHIFT_LIGHT := 0.37
const UPSHIFT_FULL := 0.92
const DOWNSHIFT_LIGHT := 0.185
const DOWNSHIFT_FULL := 0.42
const ENGINE_BRAKE_MARGIN_RPM := 300.0

## الناقل اليدوي والقابض. موضع الدواسة: 0 مرفوعة، 1 مضغوطة للآخر.
const CLUTCH_BITE_START := 0.75
const CLUTCH_BITE_END := 0.25
const CLUTCH_CAPACITY_FACTOR := 1.6
const CLUTCH_RELEASE_LOCK := 0.3
const ENGINE_INERTIA := 0.16
const IDLE_ASSIST_FRACTION := 0.45
const IDLE_ASSIST_BAND_RPM := 200.0
const COMPRESSION_HOLD_NM := 60.0
const SHIFT_NEEDS_CLUTCH := 0.6

## حدود تغيير الناقل أثناء الحركة (م/ث)
const PARK_MAX_SPEED := 0.5
const REVERSE_MAX_SPEED := 0.8

## الوقود والحرارة
const FUEL_L_PER_KWH := 0.362
const COOLANT_NORMAL_C := 90.0
const COOLANT_AMBIENT_C := 30.0
const COOLANT_WARM_UP_S := 120.0
const COOLANT_COOL_DOWN_S := 600.0

var is_manual := false
var selector: Selector = Selector.PARK
var manual_gear := MANUAL_NEUTRAL
var auto_gear := 1

var engine_running := false
## صحيح إذا كان آخر توقف للمحرك انطفاءً بسبب القابض.
var stalled := false
var rpm := 0.0
var fuel_l := 0.0
var fuel_rate_lph := 0.0
var coolant_c := COOLANT_AMBIENT_C
var clutch_locked := false
## معامل يُضعف العزم عند الضرر الميكانيكي (1 = سليم).
var health := 1.0

## نواتج الخطوة الأخيرة
## قوة الدفع عند العجلات بالنيوتن، موجبة للأمام وسالبة للخلف.
var drive_force := 0.0
## قوة كبح المحرك بالنيوتن، دائماً موجبة وتعاكس الحركة.
var engine_brake_force := 0.0

var idle_rpm: float
var redline_rpm: float
var stall_rpm: float
var wheel_radius: float
var fuel_tank_l: float

var _curve: Array = []
var _gears: Array = []
var _reverse_ratio: float
var _final_drive: float
var _efficiency: float
var _creep_force: float
var _engine_brake_nm: float
var _idle_fuel_lph: float
var _peak_torque := 0.0
var _shift_timer := 0.0
var _engine_torque_out := 0.0


func _init(spec: Dictionary) -> void:
	var engine: Dictionary = spec.get("engine", {})
	var transmission: Dictionary = spec.get("transmission", {})
	idle_rpm = engine.get("idle_rpm", 800.0)
	redline_rpm = engine.get("redline_rpm", 6000.0)
	stall_rpm = engine.get("stall_rpm", 450.0)
	_curve = engine.get("torque_curve", [[800, 80], [6000, 80]])
	_engine_brake_nm = engine.get("engine_brake_nm", 20.0)
	_idle_fuel_lph = engine.get("idle_fuel_lph", 0.7)
	for point: Array in _curve:
		_peak_torque = maxf(_peak_torque, point[1])
	is_manual = transmission.get("type", "automatic") == "manual"
	_gears = transmission.get("gears", [3.5, 2.0, 1.3, 1.0])
	_reverse_ratio = transmission.get("reverse", 3.4)
	_final_drive = transmission.get("final_drive", 4.0)
	_efficiency = transmission.get("efficiency", 0.9)
	_creep_force = transmission.get("creep_force_n", 0.0)
	wheel_radius = spec.get("wheel_radius", 0.3)
	fuel_tank_l = spec.get("fuel_tank_l", 40.0)
	fuel_l = fuel_tank_l


func gear_count() -> int:
	return _gears.size()


## العزم الأقصى للمحرك عند عدد دورات معيّن، بالاستكمال الخطي على منحنى العزم.
func torque_at(at_rpm: float) -> float:
	if _curve.is_empty():
		return 0.0
	if at_rpm <= _curve[0][0]:
		return _curve[0][1]
	for i in range(1, _curve.size()):
		if at_rpm <= _curve[i][0]:
			var low: Array = _curve[i - 1]
			var high: Array = _curve[i]
			return lerpf(low[1], high[1], (at_rpm - low[0]) / (high[0] - low[0]))
	return _curve[-1][1]


## اتجاه الحركة الذي يطلبه الناقل: 1 للأمام، -1 للخلف، 0 بلا تعشيق.
func direction() -> int:
	if is_manual:
		return signi(manual_gear)
	match selector:
		Selector.DRIVE:
			return 1
		Selector.REVERSE:
			return -1
	return 0


## نسبة التخفيض الكلية (الناقل × المحور)، أو صفر بلا تعشيق.
func current_ratio() -> float:
	if is_manual:
		if manual_gear == MANUAL_NEUTRAL:
			return 0.0
		if manual_gear == MANUAL_REVERSE:
			return _reverse_ratio * _final_drive
		return float(_gears[manual_gear - 1]) * _final_drive
	match selector:
		Selector.DRIVE:
			return float(_gears[auto_gear - 1]) * _final_drive
		Selector.REVERSE:
			return _reverse_ratio * _final_drive
	return 0.0


func is_parked() -> bool:
	return not is_manual and selector == Selector.PARK


func gear_label() -> String:
	if is_manual:
		if manual_gear == MANUAL_REVERSE:
			return "R"
		return "N" if manual_gear == MANUAL_NEUTRAL else str(manual_gear)
	return ["P", "R", "N", "D"][selector]


## مقدار تعشيق القابض: 0 مفصول، 1 معشَّق تماماً.
static func clutch_engagement(clutch_pedal: float) -> float:
	return clampf(
		(CLUTCH_BITE_START - clutch_pedal) / (CLUTCH_BITE_START - CLUTCH_BITE_END), 0.0, 1.0)


## يعيد مفتاح تلميح إن كان التشغيل مرفوضاً، أو نصاً فارغاً إن كان مسموحاً.
func start_refusal(clutch_pedal: float) -> String:
	if fuel_l <= 0.0:
		return "HINT_NO_FUEL"
	if is_manual:
		if manual_gear != MANUAL_NEUTRAL and clutch_pedal < SHIFT_NEEDS_CLUTCH:
			return "HINT_START_NEEDS_CLUTCH"
	elif selector != Selector.PARK and selector != Selector.NEUTRAL:
		return "HINT_START_NEEDS_PARK"
	return ""


func start_engine(clutch_pedal: float = 0.0) -> String:
	var refusal := start_refusal(clutch_pedal)
	if refusal.is_empty():
		engine_running = true
		stalled = false
		clutch_locked = false
		rpm = idle_rpm
	return refusal


func stop_engine() -> void:
	engine_running = false
	stalled = false


## يغيّر وضع الناقل الأوتوماتيك. يعيد مفتاح تلميح عند الرفض.
func request_selector(target: Selector, speed: float) -> String:
	if is_manual:
		return ""
	if target == Selector.PARK and absf(speed) > PARK_MAX_SPEED:
		return "HINT_STOP_BEFORE_PARK"
	if target == Selector.REVERSE and speed > REVERSE_MAX_SPEED:
		return "HINT_STOP_BEFORE_REVERSE"
	if target == Selector.DRIVE and speed < -REVERSE_MAX_SPEED:
		return "HINT_STOP_BEFORE_DRIVE"
	selector = target
	auto_gear = 1
	_shift_timer = 0.0
	return ""


## يغيّر سرعة الناقل اليدوي. يحتاج ضغط القابض.
func request_manual_gear(target: int, clutch_pedal: float, speed: float) -> String:
	if not is_manual:
		return ""
	if target < MANUAL_REVERSE or target > _gears.size():
		return ""
	if engine_running and clutch_pedal < SHIFT_NEEDS_CLUTCH and target != MANUAL_NEUTRAL:
		return "HINT_PRESS_CLUTCH"
	if target == MANUAL_REVERSE and speed > REVERSE_MAX_SPEED:
		return "HINT_STOP_BEFORE_REVERSE"
	manual_gear = target
	clutch_locked = false
	return ""


## خطوة محاكاة واحدة. speed: سرعة السيارة للأمام بالمتر/ثانية (سالبة للخلف).
func step(delta: float, throttle: float, clutch_pedal: float, speed: float) -> void:
	drive_force = 0.0
	engine_brake_force = 0.0
	_engine_torque_out = 0.0
	throttle = clampf(throttle, 0.0, 1.0)
	var ratio := current_ratio()

	if engine_running and fuel_l <= 0.0:
		engine_running = false

	if not engine_running:
		rpm = move_toward(rpm, 0.0, ENGINE_OFF_SPIN_DOWN * delta)
		fuel_rate_lph = 0.0
		# سيارة يدوية مطفأة ومعشَّقة تبقى ممسوكة بانضغاط المحرك.
		if is_manual and ratio > 0.0 and clutch_engagement(clutch_pedal) > 0.5:
			engine_brake_force = COMPRESSION_HOLD_NM * ratio / wheel_radius
		_update_coolant(delta)
		return

	if is_manual:
		_step_manual(delta, throttle, clutch_pedal, speed)
	else:
		_step_automatic(delta, throttle, speed)
	_consume_fuel(delta)
	_update_coolant(delta)


func _coupled_rpm(speed: float, ratio: float) -> float:
	return absf(speed) / wheel_radius * ratio * RPM_PER_RAD_S


func _free_rev(delta: float, throttle: float) -> void:
	var target := idle_rpm + throttle * (redline_rpm * FREE_REV_FRACTION - idle_rpm)
	rpm = lerpf(rpm, target, clampf(FREE_REV_RESPONSE * delta, 0.0, 1.0))
	_engine_torque_out = torque_at(rpm) * throttle * 0.15


func _step_automatic(delta: float, throttle: float, speed: float) -> void:
	if selector == Selector.PARK or selector == Selector.NEUTRAL:
		_free_rev(delta, throttle)
		return
	_auto_shift(delta, throttle, speed)
	var ratio := current_ratio()
	var facing := direction()
	var coupled := _coupled_rpm(speed, ratio)
	# محوّل العزم يسمح للمحرك بالدوران أسرع من العجلات عند السرعات المنخفضة.
	rpm = maxf(coupled, idle_rpm + throttle * CONVERTER_STALL_RPM)
	var torque := 0.0
	if coupled < redline_rpm:
		torque = torque_at(rpm) * throttle * health
	var slip := clampf(1.0 - coupled / maxf(rpm, 1.0), 0.0, 1.0)
	var force := torque * (1.0 + CONVERTER_MULTIPLICATION * slip) * ratio * _efficiency / wheel_radius
	# الزحف: السيارة الأوتوماتيك تتحرك ببطء عند رفع القدم عن الفرامل.
	var along := speed * facing
	var creep := _creep_force * clampf(1.0 - along / CREEP_FADE_SPEED, 0.0, 1.0)
	drive_force = facing * maxf(force, creep)
	if throttle < 0.05 and coupled > idle_rpm + ENGINE_BRAKE_MARGIN_RPM:
		engine_brake_force = _engine_brake_nm * ratio / wheel_radius
	_engine_torque_out = maxf(torque, torque_at(idle_rpm) * 0.12)


func _auto_shift(delta: float, throttle: float, speed: float) -> void:
	_shift_timer += delta
	if selector != Selector.DRIVE:
		auto_gear = 1
		return
	if _shift_timer < SHIFT_DWELL_S:
		return
	var coupled := _coupled_rpm(speed, current_ratio())
	var up_at := redline_rpm * lerpf(UPSHIFT_LIGHT, UPSHIFT_FULL, throttle)
	var down_at := redline_rpm * lerpf(DOWNSHIFT_LIGHT, DOWNSHIFT_FULL, throttle)
	if coupled > up_at and auto_gear < _gears.size():
		auto_gear += 1
		_shift_timer = 0.0
	elif coupled < down_at and auto_gear > 1:
		auto_gear -= 1
		_shift_timer = 0.0


func _step_manual(delta: float, throttle: float, clutch_pedal: float, speed: float) -> void:
	var engagement := clutch_engagement(clutch_pedal)
	if manual_gear == MANUAL_NEUTRAL or engagement <= 0.0:
		clutch_locked = false
		_free_rev(delta, throttle)
		return
	var ratio := current_ratio()
	var facing := direction()
	var coupled := _coupled_rpm(speed, ratio)
	if clutch_locked and engagement < CLUTCH_RELEASE_LOCK:
		clutch_locked = false

	if clutch_locked:
		rpm = coupled
		if rpm < stall_rpm:
			_stall(ratio)
			return
		var torque := _engine_torque(rpm, throttle)
		if torque >= 0.0:
			drive_force = facing * torque * ratio * _efficiency / wheel_radius
		else:
			engine_brake_force = -torque * ratio / wheel_radius
		_engine_torque_out = maxf(torque, 0.0)
		return

	# القابض ينزلق: المحرك والعجلات بسرعتين مختلفتين، والقابض ينقل عزماً بقدر تعشيقه.
	var capacity := _peak_torque * CLUTCH_CAPACITY_FACTOR * engagement
	var before := rpm - coupled
	var slip_sign := 1.0 if before >= 0.0 else -1.0
	var engine_torque := _engine_torque(rpm, throttle)
	rpm += (engine_torque - capacity * slip_sign) / ENGINE_INERTIA * RPM_PER_RAD_S * delta
	rpm = clampf(rpm, 0.0, redline_rpm)
	if rpm < stall_rpm:
		_stall(ratio)
		return
	if slip_sign > 0.0:
		drive_force = facing * capacity * ratio * _efficiency / wheel_radius
	else:
		engine_brake_force = capacity * ratio / wheel_radius
	_engine_torque_out = maxf(engine_torque, 0.0)
	# تساوت السرعتان: القابض يمسك.
	if before * (rpm - coupled) <= 0.0:
		rpm = coupled
		clutch_locked = true


## عزم المحرك الصافي: الاحتراق ناقص الاحتكاك، مع منظّم يحافظ على دورات الخمول.
func _engine_torque(at_rpm: float, throttle: float) -> float:
	if at_rpm >= redline_rpm:
		return -_engine_brake_nm
	var combustion := torque_at(maxf(at_rpm, idle_rpm * 0.6)) * throttle * health
	var friction := _engine_brake_nm * clampf(at_rpm / redline_rpm, 0.15, 1.0) * (1.0 - throttle)
	var idle_assist := 0.0
	if at_rpm < idle_rpm:
		var need := clampf((idle_rpm - at_rpm) / IDLE_ASSIST_BAND_RPM, 0.0, 1.0)
		idle_assist = (torque_at(idle_rpm) * IDLE_ASSIST_FRACTION + friction) * need
	return combustion - friction + idle_assist


func _stall(ratio: float) -> void:
	engine_running = false
	stalled = true
	clutch_locked = false
	drive_force = 0.0
	engine_brake_force = COMPRESSION_HOLD_NM * ratio / wheel_radius


func _consume_fuel(delta: float) -> void:
	var power_kw := _engine_torque_out * rpm / RPM_PER_RAD_S / 1000.0
	fuel_rate_lph = _idle_fuel_lph + power_kw * FUEL_L_PER_KWH
	fuel_l = maxf(fuel_l - fuel_rate_lph * delta / 3600.0, 0.0)


func _update_coolant(delta: float) -> void:
	var target := COOLANT_NORMAL_C if engine_running else COOLANT_AMBIENT_C
	var time_constant := COOLANT_WARM_UP_S if engine_running else COOLANT_COOL_DOWN_S
	coolant_c = lerpf(coolant_c, target, clampf(delta / time_constant, 0.0, 1.0))
