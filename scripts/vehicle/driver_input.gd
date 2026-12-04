class_name DriverInput
extends RefCounted
## ما يطلبه السائق في هذه اللحظة. تكتبه أدوات التحكم على الشاشة (أو لوحة المفاتيح) وتقرؤه السيارة.

## المقود: من -1 (أقصى اليمين) إلى 1 (أقصى اليسار).
var steer := 0.0
## الدواسات: من 0 (مرفوعة) إلى 1 (مضغوطة للآخر).
var throttle := 0.0
var brake := 0.0
var clutch := 0.0

## موضع إصبع اللاعب على دواستي الوقود والفرامل قبل منحنى الاستجابة (القرار 381)، و -1 إن لم تكتبه الواجهة.
var _gas_pedal := -1.0
var _brake_pedal := -1.0
## ما كتبته الواجهة مع الموضعين: إن تغيّر throttle أو brake بعدها (كتبه غيرها) فالموضع قديم.
var _gas_written := -1.0
var _brake_written := -1.0


## تكتبه واجهة القيادة: موضع الإصبع وما أرسلته الدواسة بعد منحناها (throttle و brake).
func write_pedals(gas_pedal: float, gas: float, brake_pedal: float, brake_amount: float) -> void:
	throttle = gas
	brake = brake_amount
	_gas_pedal = gas_pedal
	_brake_pedal = brake_pedal
	_gas_written = gas
	_brake_written = brake_amount


## كم ضغط السائق دواسة الوقود (موضع الإصبع لا ما تطلبه بعد المنحنى). حدود القواعد التي تسأل «هل ضغط الوقود؟»
## (الوقوف المثبّت، العالق، الزحف) تُقاس بها: منحنى 1.6 كان يجعل نصف الدواسة ثلثها. ما كتبه غير الواجهة
## (السائق الآلي، الاختبارات، لوحة المفاتيح) يُقرأ كما هو.
func gas_pressed() -> float:
	return _gas_pedal if _gas_pedal >= 0.0 and throttle == _gas_written else throttle


func brake_pressed() -> float:
	return _brake_pedal if _brake_pedal >= 0.0 and brake == _brake_written else brake


func release_all() -> void:
	_gas_pedal = -1.0
	_brake_pedal = -1.0
	steer = 0.0
	throttle = 0.0
	brake = 0.0
	clutch = 0.0
