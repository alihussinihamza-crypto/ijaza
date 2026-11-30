class_name CarControls
extends RefCounted
## حالة أدوات السيارة التي يشغّلها السائق: إشارات، مصابيح، ماسحات، حزام، فرامل يد...
## منطق خالص بلا واجهة ولا فيزياء. الواجهة تغيّر الحالة، والسيارة والعدادات تقرؤها.

signal changed

enum Indicator { OFF, LEFT, RIGHT }
enum Lights { OFF, PARKING, LOW }
enum Wipers { OFF, SLOW, FAST }

## الوميض: 1.5 مرة في الثانية (90 في الدقيقة).
const BLINK_PERIOD_S := 1.0 / 1.5
## الإشارة تُسلَّح حين يُدار المقود في اتجاهها بهذا القدر، وتنطفئ حين يعود قرب الوسط.
const CANCEL_ARM_STEER := 0.3
const CANCEL_RELEASE_STEER := 0.08

var indicator: Indicator = Indicator.OFF
var hazards := false
var lights: Lights = Lights.OFF
var high_beam := false
var wipers: Wipers = Wipers.OFF
var defog := false
var cabin_light := false
var window_open := false
var seatbelt := false
var handbrake := true
var horn := false

var _cancel_armed := false
var _blink_time := 0.0


func advance(delta: float) -> void:
	_blink_time = fmod(_blink_time + delta, BLINK_PERIOD_S)


func blink_phase_on() -> bool:
	return _blink_time < BLINK_PERIOD_S * 0.5


func left_lamp_on() -> bool:
	return (hazards or indicator == Indicator.LEFT) and blink_phase_on()


func right_lamp_on() -> bool:
	return (hazards or indicator == Indicator.RIGHT) and blink_phase_on()


func is_indicating() -> bool:
	return hazards or indicator != Indicator.OFF


## الضغط على إشارة مشتعلة يطفئها، وعلى الأخرى يحوّل إليها.
func toggle_indicator(side: Indicator) -> void:
	indicator = Indicator.OFF if indicator == side else side
	_cancel_armed = false
	_blink_time = 0.0
	changed.emit()


func toggle_hazards() -> void:
	hazards = not hazards
	_blink_time = 0.0
	changed.emit()


## الإطفاء التلقائي بعد الانعطاف. steer: من -1 إلى 1، والموجب يسار.
func update_steering(steer: float) -> void:
	if indicator == Indicator.OFF:
		return
	var toward := steer if indicator == Indicator.LEFT else -steer
	if toward > CANCEL_ARM_STEER:
		_cancel_armed = true
	elif _cancel_armed and toward < CANCEL_RELEASE_STEER:
		indicator = Indicator.OFF
		_cancel_armed = false
		changed.emit()


## مطفأة -> صغيرة -> واطئة -> مطفأة.
func cycle_lights() -> void:
	lights = ((lights + 1) % Lights.size()) as Lights
	if lights != Lights.LOW:
		high_beam = false
	changed.emit()


## الضوء العالي يعمل مع الواطئ فقط.
func toggle_high_beam() -> bool:
	if lights != Lights.LOW:
		return false
	high_beam = not high_beam
	changed.emit()
	return true


func cycle_wipers() -> void:
	wipers = ((wipers + 1) % Wipers.size()) as Wipers
	changed.emit()


func toggle(property: StringName) -> void:
	set(property, not get(property))
	changed.emit()
