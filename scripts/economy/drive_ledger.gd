class_name DriveLedger
extends Node
## دفتر القيادة: يقرأ السيارة كل خطوة في عدّاد (DriveMeter)، ويحاسب القيادة عند نهايتها (Economy).
## يعيش تحت جلسة القيادة. على الطريق يكتب في سجل المحاسبة الجاري (LawSession.record)،
## وفي ساحة التدريب (بلا محاسبة) يحمّل السجل المحفوظ ويحفظه.

var session: DrivingSession
var meter: DriveMeter
var vehicle_id := ""
## السيارة سيارة اللاعب. في مهمات الأكاديمية والاختبار هي سيارة المدرسة: لا وقود عليه ولا عدّاد صيانة.
var own_car := true
## آخر حساب: يعرضه ملخص القيادة.
var last_bill: Dictionary = {}


func setup(driving_session: DrivingSession, driven_vehicle: String, players_car: bool) -> void:
	name = "DriveLedger"
	session = driving_session
	vehicle_id = driven_vehicle
	own_car = players_car
	meter = DriveMeter.new(ContentDB.get_doc("economy"))


func _physics_process(delta: float) -> void:
	var car := session.car
	meter.advance(delta, car.odometer_m, car.drivetrain.fuel_l, car.forward_speed, car.input.throttle, car.input.brake,
		faults(), session.law != null and not session.law.ended)


## ما وقع من أخطاء في هذه القيادة: مخالفات، ملاحظات قيلت، وحوادث. زيادته تُضيع المقطع النظيف الجاري.
func faults() -> int:
	var law := session.law
	if law == null:
		return 0
	return law.engine.detected.size() + law.notes_shown + law.accidents_in_drive


## يحاسب القيادة على هذا السجل (لا يحفظه) ويبدأ عدّاداً جديداً.
func settle(record: DriverRecord) -> Dictionary:
	last_bill = Economy.new(record).settle_drive(vehicle_id, meter, own_car)
	meter.reset()
	return last_bill


## حساب قيادة الساحة: لا محاسبة فيها تحمل السجل، فيُحمَّل ويُحفظ هنا.
func settle_saved() -> Dictionary:
	if meter.distance_m <= 0.0 and meter.fuel_l <= 0.0:
		return {}
	var record := _saved_record()
	var bill := settle(record)
	record.save()
	return bill


## ينفّذ عملاً على الاقتصاد فوق السجل الصحيح ثم يحفظه. action(economy) يعيد ما يشاء.
func with_economy(action: Callable) -> Variant:
	var record := session.law.record if session.law != null else _saved_record()
	var result: Variant = action.call(Economy.new(record))
	record.save()
	return result


## خدمات فات موعدها لسيارة اللاعب: تذكير عند بدء القيادة.
func due_services() -> Array:
	if not own_car:
		return []
	return Economy.new(_saved_record()).due_services(vehicle_id)


func _saved_record() -> DriverRecord:
	return DriverRecord.load_saved(ContentDB.get_doc("rules").get("enforcement", {}))
