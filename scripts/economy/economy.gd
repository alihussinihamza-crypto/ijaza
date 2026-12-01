class_name Economy
extends RefCounted
## اقتصاد اللعبة: دخل القيادة النظيفة والدروس، كلفة الوقود والصيانة، وشراء السيارات.
## منطق خالص فوق سجل السائق: الرصيد هو رصيد السجل نفسه (الذي تُخصم منه الغرامات)، وحالة الكراج تُحفظ معه
## في حقل garage. الأرقام كلها من data/economy.json: دنانير لعبة من تصميمنا، لا مبالغ قانونية ولا أسعار سوق.
##
## في القيادة على الطريق سجلُّ السائق محمول في LawSession: يُمرَّر هو نفسه إلى هنا، ولا يُحمَّل سجل ثانٍ فوقه.

const KEEP_DAYS := 1

var record: DriverRecord
var config: Dictionary = {}

var _first_car := ""


func _init(driver_record: DriverRecord, economy_config: Dictionary = {}, first_car: String = "") -> void:
	record = driver_record
	config = economy_config if not economy_config.is_empty() else ContentDB.get_doc("economy")
	_first_car = first_car if not first_car.is_empty() else str(ContentDB.get_doc("vehicles").get("default_vehicle", ""))
	var garage := record.garage
	if not garage.has("owned"):
		garage["owned"] = []
	if not _first_car.is_empty() and not (garage.owned as Array).has(_first_car):
		# السيارة الأولى هدية: لا يبدأ أحد بلا سيارة.
		(garage.owned as Array).append(_first_car)
	for key: String in ["km", "service_km", "paid"]:
		if not garage.has(key):
			garage[key] = {}


## الاقتصاد فوق السجل المحفوظ على الجهاز. للقائمة والشاشات، لا لقيادة جارية على الطريق.
static func open() -> Economy:
	return Economy.new(DriverRecord.load_saved(ContentDB.get_doc("rules").get("enforcement", {})))


func save() -> void:
	record.save()


func balance() -> int:
	return record.balance_iqd


# --- السيارات ---------------------------------------------------------------

func owned() -> Array:
	return record.garage.owned


func owns(vehicle_id: String) -> bool:
	return owned().has(vehicle_id)


func price(vehicle_id: String) -> int:
	return int(config.get("vehicles", {}).get(vehicle_id, {}).get("price_iqd", 0))


func can_buy(vehicle_id: String) -> bool:
	return config.get("vehicles", {}).has(vehicle_id) and not owns(vehicle_id) and balance() >= price(vehicle_id)


## يشتري السيارة إن كفى الرصيد. لا شراء بالدَّين.
func buy(vehicle_id: String) -> bool:
	if not can_buy(vehicle_id):
		return false
	record.balance_iqd -= price(vehicle_id)
	owned().append(vehicle_id)
	_add("spent_cars_iqd", price(vehicle_id))
	return true


## السيارة التي تُقاد: المختارة إن كانت مملوكة، وإلا الأولى.
func usable(vehicle_id: String) -> String:
	return vehicle_id if owns(vehicle_id) else _first_car


# --- الصيانة ----------------------------------------------------------------

func services() -> Array:
	return config.get("services", [])


func service(service_id: String) -> Dictionary:
	for entry: Dictionary in services():
		if entry.get("id") == service_id:
			return entry
	return {}


## ما قطعته هذه السيارة من كيلومترات في ملكك.
func km(vehicle_id: String) -> float:
	return float(record.garage.km.get(vehicle_id, 0.0))


func km_since(vehicle_id: String, service_id: String) -> float:
	return float(record.garage.service_km.get(vehicle_id, {}).get(service_id, 0.0))


func km_left(vehicle_id: String, service_id: String) -> float:
	return float(service(service_id).get("every_km", 0.0)) - km_since(vehicle_id, service_id)


func is_due(vehicle_id: String, service_id: String) -> bool:
	return not service(service_id).is_empty() and km_left(vehicle_id, service_id) <= 0.0


func due_services(vehicle_id: String) -> Array:
	return services().filter(func(entry: Dictionary) -> bool: return is_due(vehicle_id, str(entry.id)))


func can_pay_service(vehicle_id: String, service_id: String) -> bool:
	return owns(vehicle_id) and not service(service_id).is_empty() and balance() >= int(service(service_id).get("price_iqd", 0))


func pay_service(vehicle_id: String, service_id: String) -> bool:
	if not can_pay_service(vehicle_id, service_id):
		return false
	var cost := int(service(service_id).get("price_iqd", 0))
	record.balance_iqd -= cost
	if not record.garage.service_km.has(vehicle_id):
		record.garage.service_km[vehicle_id] = {}
	record.garage.service_km[vehicle_id][service_id] = 0.0
	_add("spent_service_iqd", cost)
	return true


## أثر الصيانة المتأخرة: كل خدمة فات موعدها تزيد كلفة الوقود بنسبتها. 1.0 = لا أثر.
func fuel_factor(vehicle_id: String) -> float:
	var percent := 0.0
	for entry: Dictionary in due_services(vehicle_id):
		percent += float(entry.get("overdue_fuel_percent", 0.0))
	return 1.0 + percent / 100.0


func fuel_price() -> int:
	return int(config.get("fuel", {}).get("price_per_litre_iqd", 0))


# --- حساب نهاية القيادة -----------------------------------------------------

## يحاسب قيادة واحدة: مكافأة المقاطع النظيفة، وكلفة الوقود، وعدّاد الصيانة.
## own_car: السيارة سيارة اللاعب. في مهمات الأكاديمية والاختبار السيارة سيارة المدرسة: لا وقود ولا عدّاد.
## يعيد ما يعرضه ملخص القيادة: clean_iqd, fuel_iqd, fuel_l, net_iqd, due (خدمات صار موعدها).
func settle_drive(vehicle_id: String, meter: DriveMeter, own_car: bool = true) -> Dictionary:
	var rewards: Dictionary = config.get("rewards", {})
	var clean := meter.clean_stretches * int(rewards.get("clean_stretch_iqd", 0))
	var fuel := 0
	var due_before := due_services(vehicle_id).size()
	if own_car and owns(vehicle_id):
		fuel = roundi(meter.fuel_l * fuel_price() * fuel_factor(vehicle_id))
		var driven := meter.distance_m / 1000.0
		record.garage.km[vehicle_id] = km(vehicle_id) + driven
		if not record.garage.service_km.has(vehicle_id):
			record.garage.service_km[vehicle_id] = {}
		for entry: Dictionary in services():
			record.garage.service_km[vehicle_id][entry.id] = km_since(vehicle_id, str(entry.id)) + driven
	record.balance_iqd += clean - fuel
	_add("earned_iqd", clean)
	_add("spent_fuel_iqd", fuel)
	var due: Array = []
	if own_car:
		for entry: Dictionary in due_services(vehicle_id):
			due.append(str(entry.id))
	return {"clean_iqd": clean, "fuel_iqd": fuel, "fuel_l": meter.fuel_l if own_car else 0.0,
		"net_iqd": clean - fuel, "due": due, "newly_due": due.size() > due_before}


# --- المكافآت ---------------------------------------------------------------

## مكافأة تُدفع مرة واحدة لكل مفتاح (درس، أسئلة وحدة، اختبار). تعيد ما دُفع، أو صفراً إن كانت دُفعت.
func reward_once(kind: String, key: String) -> int:
	var paid_key := kind + ":" + key
	if record.garage.paid.has(paid_key):
		return 0
	var amount := int(config.get("rewards", {}).get(kind + "_iqd", 0))
	record.garage.paid[paid_key] = true
	return _pay(amount)


## مكافأة المهمة: مبلغ عند أول إنجاز، ومبلغ عن كل نجمة لم تُدفع من قبل. إعادة المهمة بنجوم أكثر تدفع الفرق فقط.
func reward_mission(mission_id: String, stars: int) -> int:
	var rewards: Dictionary = config.get("rewards", {})
	var paid_key := "mission:" + mission_id
	var total := 0
	var had := -1
	if record.garage.paid.has(paid_key):
		had = int(record.garage.paid[paid_key])
	else:
		total += int(rewards.get("mission_iqd", 0))
	if stars > maxi(had, 0):
		total += (stars - maxi(had, 0)) * int(rewards.get("mission_star_iqd", 0))
	record.garage.paid[paid_key] = maxi(had, stars)
	return _pay(total)


## مكافأة التحدي اليومي: مرة في اليوم لكل تحدٍّ.
func reward_daily(challenge_id: String, date: String, amount: int) -> int:
	if daily_done(challenge_id, date):
		return 0
	var daily: Dictionary = record.garage.get("daily", {})
	if str(daily.get("date", "")) != date:
		# يوم جديد: ما أُنجز أمس لا يُحفظ.
		daily = {"date": date, "done": []}
	(daily.done as Array).append(challenge_id)
	record.garage["daily"] = daily
	return _pay(amount)


func daily_done(challenge_id: String, date: String) -> bool:
	var daily: Dictionary = record.garage.get("daily", {})
	return str(daily.get("date", "")) == date and (daily.get("done", []) as Array).has(challenge_id)


func total(key: String) -> int:
	return int(record.garage.get(key, 0))


func _pay(amount: int) -> int:
	record.balance_iqd += amount
	_add("earned_iqd", amount)
	return amount


func _add(key: String, amount: int) -> void:
	record.garage[key] = int(record.garage.get(key, 0)) + amount
