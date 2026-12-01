class_name DrivingObservation
extends RefCounted
## لقطة من القيادة في لحظة: كل ما يحتاجه محرك القواعد ليحكم، بلا اعتماد على الفيزياء أو المشهد.
## في اللعبة يملؤها RuleObserver كل خطوة، وفي الاختبارات تُملأ يدوياً.

var time := 0.0
var delta := 1.0 / 60.0
## في المستوى الأفقي: Vector2(x, z).
var position := Vector2.ZERO
## اتجاه مقدمة السيارة.
var heading := Vector2(0, 1)
var velocity := Vector2.ZERO
var car_length := 3.7

## الشبكة والمسار الأقرب (null خارج الطرق أو في ساحة التدريب).
var network: RoadNetwork
var lane: LaneSegment
var lane_s := 0.0
var lane_lateral := 0.0

var seatbelt := true
## 1 إشارة يسار، -1 يمين، 0 مطفأة.
var indicator := 0
var hazards := false
var high_beam := false
var handbrake := false
var in_park := false
var engine_running := true
var phone_in_use := false
var night := false
## الطقس: مطر الآن، ورؤية ضعيفة (ليل أو مطر أو غبار أو ضباب).
var raining := false
var low_visibility := false
## الضوء الواطئ مضاء، والماسحات تعمل.
var lights_on := true
var wipers_on := true
## آخر مرة نظر فيها السائق في مرآة أو فوق كتفه.
var last_mirror_check := -INF
## تباطؤ الفرملة بالمتر/ثانية² (موجب عند الفرملة).
var braking := 0.0
## ضغط دواسة الوقود 0..1: يفرّق بين سيارة يقودها صاحبها وسيارة تزحف وحدها في D.
var throttle := 0.0
## مركبات أخرى قريبة: قواميس فيها id, position, velocity, length.
var vehicles: Array = []
## مواضع المشاة الموجودين على الطريق.
var walkers: Array[Vector2] = []
## صحيح أثناء إيقاف رجل المرور أو بعد حادث: الوقوف هنا مطلوب لا مخالفة.
var stop_is_required := false
## السيارة خارج حدود الإسفلت (على الرصيف أو ما وراءه).
var off_road := false


func speed() -> float:
	return velocity.length()


## توقف متعمَّد: السيارة واقفة والسائق ثبّتها.
func parked() -> bool:
	return speed() < 0.2 and (handbrake or in_park or not engine_running)


## أوقفها السائق بقراره: فرامل اليد أو وضع P. محرك انطفأ وحده ليس وقوفاً.
func parked_on_purpose() -> bool:
	return speed() < 0.2 and (handbrake or in_park)


func front_s() -> float:
	return lane_s + car_length * 0.5
