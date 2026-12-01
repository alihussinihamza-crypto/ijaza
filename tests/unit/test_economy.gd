extends GutTest
## الاقتصاد: دخل القيادة النظيفة والدروس، كلفة الوقود والصيانة، وشراء السيارات. منطق خالص فوق سجل السائق.

const SAVE := "user://test_economy_record.json"

const CONFIG := {
	"rewards": {"clean_stretch_m": 500, "clean_stretch_iqd": 2000, "lesson_iqd": 1000, "mission_iqd": 10000, "mission_star_iqd": 2500},
	"fuel": {"price_per_litre_iqd": 4000},
	"meter": {"sample_s": 0.25, "harsh_brake_ms2": 6.0, "harsh_accel_ms2": 3.0, "pedal_min": 0.5, "event_gap_s": 1.0},
	"services": [
		{"id": "oil", "every_km": 10, "price_iqd": 20000, "overdue_fuel_percent": 25},
		{"id": "tyres", "every_km": 30, "price_iqd": 100000, "overdue_fuel_percent": 10},
	],
	"vehicles": {"first": {"price_iqd": 0}, "second": {"price_iqd": 500000}, "dear": {"price_iqd": 5000000}},
}

var _saved_path := ""


func before_all() -> void:
	_saved_path = DriverRecord.save_path
	DriverRecord.save_path = SAVE


func before_each() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func after_all() -> void:
	before_each()
	DriverRecord.save_path = _saved_path


func _economy(balance: int = 1000000) -> Economy:
	return Economy.new(DriverRecord.new({"starting_balance_iqd": balance}), CONFIG, "first")


func _meter() -> DriveMeter:
	return DriveMeter.new(CONFIG)


## يقود العدّاد مسافة بسرعة ثابتة، بخطوات فيزياء.
func _drive(meter: DriveMeter, metres: float, from_m: float = 0.0, faults: int = 0, tank: float = 40.0, burn_l: float = 0.0) -> void:
	var steps := int(metres)
	for i in steps + 1:
		meter.advance(1.0 / 60.0, from_m + float(i), tank - burn_l * float(i) / maxf(steps, 1), 10.0, 0.2, 0.0, faults, true)


# --- العدّاد -----------------------------------------------------------------

func test_meter_pays_a_stretch_only_when_it_is_driven_clean() -> void:
	var meter := _meter()
	_drive(meter, 1200.0)
	assert_eq(meter.clean_stretches, 2, "two full stretches of 500 m")
	assert_almost_eq(meter.distance_m, 1200.0, 0.01)
	assert_almost_eq(meter.run_m(), 200.0, 0.01)


func test_a_fault_loses_the_stretch_in_progress_and_no_more() -> void:
	var meter := _meter()
	_drive(meter, 700.0)
	assert_eq(meter.clean_stretches, 1)
	_drive(meter, 400.0, 700.0, 1)
	assert_eq(meter.clean_stretches, 1, "the 200 m before the violation are gone: 400 m is not a stretch")
	_drive(meter, 100.0, 1100.0, 1)
	assert_eq(meter.clean_stretches, 2, "500 m since the fault")


func test_meter_counts_no_clean_stretch_where_there_is_no_law() -> void:
	var meter := _meter()
	for i in 2000:
		meter.advance(1.0 / 60.0, float(i), 40.0, 10.0, 0.2, 0.0, 0, false)
	assert_eq(meter.clean_stretches, 0, "the yard has no rules to keep")
	assert_almost_eq(meter.distance_m, 1999.0, 0.01)


func test_meter_reads_fuel_from_the_tank_and_survives_a_car_reset() -> void:
	var meter := _meter()
	_drive(meter, 600.0, 0.0, 0, 40.0, 0.5)
	assert_almost_eq(meter.fuel_l, 0.5, 0.001)
	# «أعد من البداية»: العدّاد يعود صفراً والخزان يمتلئ. لا مسافة سالبة ولا وقود سالب.
	meter.advance(1.0 / 60.0, 0.0, 40.0, 0.0, 0.0, 0.0, 0, true)
	assert_almost_eq(meter.fuel_l, 0.5, 0.001)
	assert_almost_eq(meter.distance_m, 600.0, 0.01)


func test_meter_counts_harsh_braking_and_harsh_take_off_once_each() -> void:
	var meter := _meter()
	var speed := 20.0
	for i in 60:
		# 8 م/ث² مع الفرامل: فرملة عنيفة، تُعدّ مرة واحدة ما دامت متصلة.
		speed = maxf(speed - 8.0 / 60.0, 0.0)
		meter.advance(1.0 / 60.0, 0.0, 40.0, speed, 0.0, 1.0, 0, true)
	assert_eq(meter.harsh_brakes, 1)
	assert_eq(meter.harsh_accels, 0)
	for i in 120:
		meter.advance(1.0 / 60.0, 0.0, 40.0, 0.0, 0.0, 0.0, 0, true)
	speed = 0.0
	for i in 60:
		speed += 4.0 / 60.0
		meter.advance(1.0 / 60.0, 0.0, 40.0, speed, 1.0, 0.0, 0, true)
	assert_eq(meter.harsh_accels, 1)


func test_gentle_driving_and_a_crash_are_not_harsh_pedal_work() -> void:
	var meter := _meter()
	var speed := 20.0
	for i in 240:
		speed = maxf(speed - 3.0 / 60.0, 0.0)
		meter.advance(1.0 / 60.0, 0.0, 40.0, speed, 0.0, 0.8, 0, true)
	assert_eq(meter.harsh_brakes, 0, "3 m/s2 is ordinary braking")
	# اصطدام: السرعة تسقط إلى الصفر بلا فرامل.
	for i in 30:
		meter.advance(1.0 / 60.0, 0.0, 40.0, 15.0, 0.3, 0.0, 0, true)
	for i in 30:
		meter.advance(1.0 / 60.0, 0.0, 40.0, 0.0, 0.0, 0.0, 0, true)
	assert_eq(meter.harsh_brakes, 0, "a wall is not the brake pedal")


# --- الحساب ------------------------------------------------------------------

func test_the_first_car_is_owned_for_free_and_the_balance_is_the_records() -> void:
	var economy := _economy(1000000)
	assert_true(economy.owns("first"))
	assert_eq(economy.balance(), 1000000)
	assert_eq(economy.price("first"), 0)
	assert_false(economy.can_buy("first"), "already owned")


func test_settling_a_drive_pays_clean_stretches_and_charges_fuel() -> void:
	var economy := _economy(0)
	var meter := _meter()
	_drive(meter, 1500.0, 0.0, 0, 40.0, 0.25)
	var bill := economy.settle_drive("first", meter)
	assert_eq(bill.clean_iqd, 6000)
	assert_eq(bill.fuel_iqd, 1000, "a quarter of a litre at 4000")
	assert_eq(bill.net_iqd, 5000)
	assert_eq(economy.balance(), 5000)
	assert_almost_eq(economy.km("first"), 1.5, 0.001)
	assert_almost_eq(economy.km_since("first", "oil"), 1.5, 0.001)


func test_the_academy_car_costs_the_player_no_fuel_and_no_wear() -> void:
	var economy := _economy(0)
	var meter := _meter()
	_drive(meter, 1000.0, 0.0, 0, 40.0, 0.5)
	var bill := economy.settle_drive("first", meter, false)
	assert_eq(bill.fuel_iqd, 0)
	assert_eq(bill.clean_iqd, 4000, "clean driving is still rewarded")
	assert_almost_eq(economy.km("first"), 0.0, 0.001)


func test_service_falls_due_by_distance_and_overdue_service_burns_more_fuel() -> void:
	var economy := _economy(0)
	assert_false(economy.is_due("first", "oil"))
	assert_almost_eq(economy.fuel_factor("first"), 1.0, 0.001)
	var meter := _meter()
	_drive(meter, 10500.0)
	var bill := economy.settle_drive("first", meter)
	assert_true(economy.is_due("first", "oil"))
	assert_false(economy.is_due("first", "tyres"))
	assert_eq(bill.due, ["oil"])
	assert_true(bill.newly_due, "the summary can say so once")
	assert_almost_eq(economy.fuel_factor("first"), 1.25, 0.001)
	var second := _meter()
	_drive(second, 100.0, 0.0, 0, 40.0, 1.0)
	var before := economy.balance()
	var next := economy.settle_drive("first", second)
	assert_eq(next.fuel_iqd, 5000, "one litre at 4000, plus a quarter for the old oil")
	assert_eq(economy.balance(), before - 5000)
	assert_false(next.newly_due, "already known")


func test_paying_for_a_service_resets_its_counter_and_needs_the_money() -> void:
	var economy := _economy(15000)
	var meter := _meter()
	for i in 12:
		meter.advance(1.0, float(i) * 1000.0, 40.0, 10.0, 0.2, 0.0, 0, false)
	economy.settle_drive("first", meter)
	assert_true(economy.is_due("first", "oil"))
	assert_false(economy.pay_service("first", "oil"), "15,000 does not buy a 20,000 service")
	assert_true(economy.is_due("first", "oil"))
	economy.record.balance_iqd = 50000
	assert_true(economy.pay_service("first", "oil"))
	assert_eq(economy.balance(), 30000)
	assert_false(economy.is_due("first", "oil"))
	assert_almost_eq(economy.km_since("first", "tyres"), 11.0, 0.001, "the tyres keep their own count")
	assert_almost_eq(economy.fuel_factor("first"), 1.0, 0.001)


func test_buying_a_car_needs_the_whole_price() -> void:
	var economy := _economy(600000)
	assert_false(economy.can_buy("dear"))
	assert_false(economy.buy("dear"))
	assert_true(economy.buy("second"))
	assert_true(economy.owns("second"))
	assert_eq(economy.balance(), 100000)
	assert_false(economy.buy("second"), "not twice")
	assert_false(economy.buy("no_such_car"))
	assert_eq(economy.usable("dear"), "first", "a car you do not own is not the one you drive")
	assert_eq(economy.usable("second"), "second")


func test_a_fine_can_take_the_balance_below_zero_and_then_nothing_can_be_bought() -> void:
	var economy := _economy(10000)
	economy.record.add_violation({"id": "speeding"}, {"id": "speeding", "fine_iqd": 200000}, DriverRecord.SOURCE_OFFICER, "residential", "2026-12-01")
	assert_eq(economy.balance(), -190000)
	assert_false(economy.can_pay_service("first", "oil"))
	assert_false(economy.can_buy("second"))


func test_lesson_reward_is_paid_once() -> void:
	var economy := _economy(0)
	assert_eq(economy.reward_once("lesson", "u1_l1"), 1000)
	assert_eq(economy.reward_once("lesson", "u1_l1"), 0)
	assert_eq(economy.reward_once("lesson", "u1_l2"), 1000)
	assert_eq(economy.balance(), 2000)
	assert_eq(economy.total("earned_iqd"), 2000)


func test_mission_reward_pays_the_first_finish_and_only_new_stars_after() -> void:
	var economy := _economy(0)
	assert_eq(economy.reward_mission("m1", 1), 12500)
	assert_eq(economy.reward_mission("m1", 1), 0, "the same result again pays nothing")
	assert_eq(economy.reward_mission("m1", 3), 5000, "two new stars")
	assert_eq(economy.reward_mission("m1", 2), 0, "a worse run takes nothing back")
	assert_eq(economy.reward_mission("m1", 3), 0)
	assert_eq(economy.balance(), 17500)


func test_daily_reward_is_once_a_day_per_challenge() -> void:
	var economy := _economy(0)
	assert_eq(economy.reward_daily("smooth", "2026-12-01", 8000), 8000)
	assert_true(economy.daily_done("smooth", "2026-12-01"))
	assert_eq(economy.reward_daily("smooth", "2026-12-01", 8000), 0)
	assert_eq(economy.reward_daily("parking", "2026-12-01", 5000), 5000)
	assert_false(economy.daily_done("smooth", "2026-12-02"))
	assert_eq(economy.reward_daily("smooth", "2026-12-02", 8000), 8000, "a new day")
	assert_false(economy.daily_done("parking", "2026-12-02"), "yesterday is forgotten")


# --- الحفظ -------------------------------------------------------------------

func test_the_garage_is_saved_with_the_driver_record() -> void:
	var enforcement := {"starting_balance_iqd": 600000}
	var economy := Economy.new(DriverRecord.load_saved(enforcement), CONFIG, "first")
	economy.buy("second")
	economy.reward_mission("m1", 2)
	var meter := _meter()
	_drive(meter, 2000.0)
	economy.settle_drive("second", meter)
	economy.save()
	var again := Economy.new(DriverRecord.load_saved(enforcement), CONFIG, "first")
	assert_true(again.owns("second"))
	assert_eq(again.balance(), economy.balance())
	assert_almost_eq(again.km("second"), 2.0, 0.001)
	assert_eq(again.reward_mission("m1", 2), 0, "what was paid stays paid after a reload")
	assert_eq(again.reward_mission("m1", 3), 2500)


func test_a_record_saved_before_the_economy_still_loads() -> void:
	# ملف من نسخة 0.5.0: لا حقل garage فيه. الرصيد والمخالفات تبقى، والسيارة الأولى تُمنح.
	var old := {"version": DriverRecord.VERSION, "balance_iqd": 750000, "entries": [], "accidents": 2, "note_counts": {"tailgating": 3}}
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	var record := DriverRecord.load_saved({"starting_balance_iqd": 1000000})
	assert_eq(record.balance_iqd, 750000)
	assert_eq(record.accidents, 2)
	var economy := Economy.new(record, CONFIG, "first")
	assert_eq(economy.owned(), ["first"])
	assert_almost_eq(economy.km("first"), 0.0, 0.001)


# --- ملف البيانات ------------------------------------------------------------

func test_every_vehicle_has_a_game_price_and_the_first_car_is_free() -> void:
	var config := ContentDB.get_doc("economy")
	var first := str(ContentDB.get_doc("vehicles").default_vehicle)
	for vehicle: Dictionary in ContentDB.get_records("vehicles"):
		assert_true((config.vehicles as Dictionary).has(vehicle.id), "%s has a price" % vehicle.id)
		assert_gte(int(config.vehicles[vehicle.id].price_iqd), 0)
	assert_eq(int(config.vehicles[first].price_iqd), 0)
	for entry: Dictionary in config.services:
		assert_gt(float(entry.every_km), 0.0)
		assert_gt(int(entry.price_iqd), 0)
		assert_ne(str(entry.title.ar), "")
		assert_ne(str(entry.why.ar), "")
	assert_gt(int(config.fuel.price_per_litre_iqd), 0)


func test_clean_driving_earns_more_than_the_fuel_it_burns() -> void:
	# قيادة نظيفة كيلومتراً في السيارة الأولى يجب أن تُربح: وإلا عاقبت اللعبة من يقود جيداً.
	var config := ContentDB.get_doc("economy")
	var per_km := 1000.0 / float(config.rewards.clean_stretch_m) * float(config.rewards.clean_stretch_iqd)
	# لتر لكل عشرة كيلومترات تقدير سخيّ لاستهلاك المدينة.
	assert_gt(per_km, 0.1 * float(config.fuel.price_per_litre_iqd) * 2.0)
