extends GutTest
## الاقتصاد في اللعبة الفعلية: حساب القيادة عند نهايتها (في الساحة وعلى الطريق)، والكراج بأزراره.

const SESSION_SCENE := "res://scenes/world/driving_session.tscn"
const MENU_SCENE := "res://scenes/ui/boot_screen.tscn"
const RECORD := "user://test_economy_session_record.json"
const PROGRESS := "user://test_economy_session_academy.json"

var _saved: Dictionary = {}


func before_all() -> void:
	_saved = {"record": DriverRecord.save_path, "progress": AcademyProgress.save_path,
		"map": GameSettings.value("game/map"), "vehicle": GameSettings.value("game/vehicle")}
	DriverRecord.save_path = RECORD
	AcademyProgress.save_path = PROGRESS


func before_each() -> void:
	for path: String in [RECORD, PROGRESS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	SaveSystem.set_setting("game/vehicle", "")
	SaveSystem.set_setting(DrivingSession.MISSION_SETTING, "")
	Localization.apply_locale("ar", false)


func after_all() -> void:
	before_each()
	DriverRecord.save_path = _saved.record
	AcademyProgress.save_path = _saved.progress
	SaveSystem.set_setting("game/map", _saved.map)
	SaveSystem.set_setting("game/vehicle", _saved.vehicle)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _session(map_id: String) -> DrivingSession:
	SaveSystem.set_setting("game/map", map_id)
	var session: DrivingSession = load(SESSION_SCENE).instantiate()
	add_child_autofree(session)
	session.hud.set_process(false)
	await _frames(10)
	return session


func _start_and_drive(session: DrivingSession, frames: int) -> void:
	var car := session.car
	car.controls.seatbelt = true
	session.toggle_engine()
	car.drivetrain.selector = Drivetrain.Selector.DRIVE
	car.controls.handbrake = false
	car.input.throttle = 0.5
	await _frames(frames)
	car.input.throttle = 0.0
	car.input.brake = 1.0
	await _frames(120)


func test_a_drive_in_the_yard_is_charged_for_its_fuel_when_the_player_leaves() -> void:
	var session: DrivingSession = await _session("training_yard")
	var first := str(ContentDB.get_doc("vehicles").default_vehicle)
	assert_eq(session.ledger.vehicle_id, first)
	assert_true(session.ledger.own_car)
	await _start_and_drive(session, 300)
	assert_gt(session.ledger.meter.distance_m, 10.0)
	assert_gt(session.ledger.meter.fuel_l, 0.0, "the engine burned fuel")
	assert_eq(session.ledger.meter.clean_stretches, 0, "no rules to keep in the yard, so no clean-driving pay")
	var driven := session.ledger.meter.distance_m
	var bill := session.ledger.settle_saved()
	assert_gt(int(bill.fuel_iqd), 0)
	var economy := Economy.open()
	assert_eq(economy.balance(), int(ContentDB.get_doc("rules").enforcement.starting_balance_iqd) - int(bill.fuel_iqd))
	assert_almost_eq(economy.km(first), driven / 1000.0, 0.001)
	assert_true(session.ledger.settle_saved().is_empty(), "nothing is charged twice")


func test_the_drive_summary_on_the_road_carries_the_money_and_the_saved_balance_agrees() -> void:
	var session: DrivingSession = await _session("residential")
	await _start_and_drive(session, 240)
	# مقطعان نظيفان كأنهما قيدا: قيادة كيلومتر كامل في اختبار تطول، والعدّاد نفسه مختبَر في test_economy.
	session.ledger.meter.clean_stretches = 2
	var summary := session.law.end_drive(LawSession.REASON_EXIT)
	var money: Dictionary = summary.money
	var rewards: Dictionary = ContentDB.get_doc("economy").rewards
	assert_eq(int(money.clean_iqd), 2 * int(rewards.clean_stretch_iqd))
	assert_gt(int(money.fuel_iqd), 0)
	var expected := int(ContentDB.get_doc("rules").enforcement.starting_balance_iqd) + int(money.net_iqd)
	assert_eq(int(summary.balance_iqd), expected, "the summary shows the balance after the drive is settled")
	assert_eq(Economy.open().balance(), expected, "and that is what was saved")
	assert_eq(session.ledger.meter.clean_stretches, 0, "the next drive starts a new count")
	get_tree().paused = false


func test_a_violation_on_the_road_loses_the_clean_stretch_in_progress() -> void:
	var session: DrivingSession = await _session("residential")
	await _start_and_drive(session, 200)
	var run := session.ledger.meter.run_m()
	assert_gt(run, 2.0)
	session.law.engine.detected.append("no_signal")
	await _frames(3)
	assert_lt(session.ledger.meter.run_m(), 1.0, "the stretch starts again from the fault")
	session.law.end_drive(LawSession.REASON_EXIT)
	get_tree().paused = false


func test_a_car_the_player_does_not_own_is_not_the_one_he_drives() -> void:
	SaveSystem.set_setting("game/vehicle", "suv_4x4")
	var session: DrivingSession = await _session("training_yard")
	assert_eq(str(session.car.spec.id), str(ContentDB.get_doc("vehicles").default_vehicle))
	session.hud._next_vehicle()
	assert_eq(str(SaveSystem.get_setting("game/vehicle")), "suv_4x4", "with one car owned the pause-menu button changes nothing")


func test_an_academy_mission_is_driven_in_the_schools_car_at_no_cost() -> void:
	SaveSystem.set_setting(DrivingSession.MISSION_SETTING, "m_unit_2")
	var session: DrivingSession = await _session("training_yard")
	assert_false(session.ledger.own_car)
	await _start_and_drive(session, 200)
	var bill := session.ledger.settle_saved()
	assert_eq(int(bill.get("fuel_iqd", 0)), 0)
	assert_eq(Economy.open().balance(), int(ContentDB.get_doc("rules").enforcement.starting_balance_iqd))


# --- الكراج ------------------------------------------------------------------

func _menu() -> Control:
	var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate()
	add_child_autofree(menu)
	await get_tree().process_frame
	return menu


func _press(root: Node, button_name: String) -> void:
	var button := root.find_child(button_name, true, false) as Button
	assert_not_null(button, button_name)
	if button != null:
		assert_false(button.disabled, button_name + " can be pressed")
		button.pressed.emit()


func test_the_menu_shows_the_balance_and_opens_the_garage() -> void:
	var menu: Control = await _menu()
	var start := int(ContentDB.get_doc("rules").enforcement.starting_balance_iqd)
	assert_eq((menu.find_child("Balance", true, false) as Label).text, LawHud.format_iqd(start))
	_press(menu, "Garage")
	assert_true(menu._academy.visible)
	menu.go_back()
	assert_false(menu._academy.visible, "back closes the garage")
	assert_false(menu.exit_dialog_open())


func test_buying_a_car_in_the_garage_takes_its_price_and_selects_it() -> void:
	var menu: Control = await _menu()
	_press(menu, "Garage")
	var price := int(ContentDB.get_doc("economy").vehicles.sedan_manual.price_iqd)
	var start := Economy.open().balance()
	_press(menu, "Buy_sedan_manual")
	var economy := Economy.open()
	assert_true(economy.owns("sedan_manual"))
	assert_eq(economy.balance(), start - price)
	assert_eq(GameSettings.vehicle_id(), "sedan_manual", "the new car is the one to drive")
	assert_null(menu.find_child("Buy_sedan_manual", true, false), "the page is redrawn: nothing left to buy here")
	var dear := menu.find_child("Buy_suv_4x4", true, false) as Button
	assert_true(dear.disabled, "what is left does not buy the dearest car")
	menu.go_back()
	assert_eq((menu.find_child("Balance", true, false) as Label).text, LawHud.format_iqd(start - price), "the menu shows the new balance")
	# والسيارة المشتراة هي التي تُقاد.
	var session: DrivingSession = await _session("training_yard")
	assert_eq(str(session.car.spec.id), "sedan_manual")


func test_an_overdue_service_is_announced_and_paid_in_the_garage() -> void:
	var first := str(ContentDB.get_doc("vehicles").default_vehicle)
	var economy := Economy.open()
	var oil := economy.service("oil")
	var meter := DriveMeter.new(ContentDB.get_doc("economy"))
	meter.advance(1.0, 0.0, 30.0, 10.0, 0.2, 0.0, 0, false)
	meter.advance(1.0, float(oil.every_km) * 1000.0 + 50.0, 30.0, 10.0, 0.2, 0.0, 0, false)
	economy.settle_drive(first, meter)
	economy.save()
	var menu: Control = await _menu()
	assert_eq((menu.find_child("Garage", true, false) as Button).text, "MENU_GARAGE_DUE", "the menu button says a service is due")
	_press(menu, "Garage")
	var before := Economy.open().balance()
	_press(menu, "Pay_%s_oil" % first)
	var after := Economy.open()
	assert_false(after.is_due(first, "oil"))
	assert_eq(after.balance(), before - int(oil.price_iqd))
	menu.go_back()
	assert_eq((menu.find_child("Garage", true, false) as Button).text, "MENU_GARAGE")
	# السيارة المتأخرة صيانتها تذكّر سائقها عند الانطلاق.
	assert_ne(tr("TOAST_SERVICE_DUE"), "TOAST_SERVICE_DUE")


func test_finishing_a_lesson_pays_once() -> void:
	var menu: Control = await _menu()
	var screen: LicenceScreen = menu._academy
	screen.open()
	var start := Economy.open().balance()
	assert_eq(screen._reward("lesson", "some_lesson"), int(ContentDB.get_doc("economy").rewards.lesson_iqd))
	assert_eq(screen._reward("lesson", "some_lesson"), 0)
	assert_eq(Economy.open().balance(), start + int(ContentDB.get_doc("economy").rewards.lesson_iqd))


# --- مسار الإجازة في القائمة ---------------------------------------------------

func test_the_path_is_the_first_button_and_takes_the_player_to_the_next_step() -> void:
	var menu: Control = await _menu()
	var path := menu.find_child("Path", true, false) as Button
	assert_eq(path.get_index(), 0, "the licence path is the first button of its column")
	path.pressed.emit()
	var screen: LicenceScreen = menu._academy
	assert_true(screen.visible)
	assert_false((screen.find_child("Stage_yard", true, false) as Button).disabled)
	assert_true((screen.find_child("Stage_residential", true, false) as Button).disabled, "later stages wait")
	assert_false((screen.find_child("Stage_final", true, false) as Button).disabled, "the final stage can be entered: its two exams are always open")
	var first_lesson: Dictionary = ContentDB.find_record("lessons", "unit_1").lessons[0]
	assert_eq(screen.path.next_text(LicencePath.next_step(screen.progress)), tr("PATH_NEXT_LESSON") % str(first_lesson.title.ar))
	_press(menu, "PathGo")
	assert_eq(screen._title.text, tr("ACADEMY_UNIT") % 1 + "  " + str(ContentDB.find_record("lessons", "unit_1").title.ar), "the unit page opens")
	menu.go_back()
	_press(menu, "Stage_yard")
	assert_false((screen.find_child("Unit_unit_1", true, false) as Button).disabled)
	assert_true((screen.find_child("Unit_unit_7", true, false) as Button).disabled, "units open in path order")
	menu.go_back()
	menu.go_back()
	assert_false(screen.visible)
