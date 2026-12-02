class_name GaragePages
extends RefCounted
## الكراج: سيارات اللاعب (اختيار وشراء)، والصيانة المستحقة ودفعها، وشرح كلفة الوقود.
## الأرقام من data/economy.json (دنانير لعبة). كل زر ينادي Economy ثم يحفظ ويعيد رسم الصفحة.

const BUTTON := Vector2(250, 70)

var screen: LicenceScreen


func _init(owner_screen: LicenceScreen) -> void:
	screen = owner_screen


## السيارة التي تُقاد الآن: المختارة إن كانت مملوكة.
static func current_vehicle(economy: Economy) -> String:
	return economy.usable(GameSettings.vehicle_id())


func page_home() -> void:
	var economy := Economy.open()
	var current := current_vehicle(economy)
	screen.set_title(screen.tr("GARAGE_TITLE"))
	screen.add(screen.text(screen.tr("GARAGE_NOTE"), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	for vehicle: Dictionary in ContentDB.get_records("vehicles"):
		_vehicle_card(economy, vehicle, str(vehicle.id) == current)
	var fuel := screen.card()
	screen.add(fuel.get_parent())
	fuel.add_child(screen.label("GARAGE_FUEL", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
	fuel.add_child(screen.text(screen.tr("GARAGE_FUEL_TEXT"), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
	fuel.add_child(_figure("GARAGE_FUEL_PRICE", LawHud.format_iqd(economy.fuel_price())))
	fuel.add_child(_figure("GARAGE_SPENT_FUEL", LawHud.format_iqd(economy.total("spent_fuel_iqd"))))
	fuel.add_child(_figure("GARAGE_SPENT_SERVICE", LawHud.format_iqd(economy.total("spent_service_iqd"))))
	fuel.add_child(_figure("GARAGE_EARNED", LawHud.format_iqd(economy.total("earned_iqd"))))


func _vehicle_card(economy: Economy, vehicle: Dictionary, current: bool) -> void:
	var id := str(vehicle.id)
	var owned := economy.owns(id)
	var box := screen.card(UiTheme.SIGN_BLUE_DARK if current else UiTheme.ASPHALT)
	screen.add(box.get_parent())
	var head := screen.row()
	box.add_child(head)
	var name := screen.text(ContentDB.localized(vehicle.get("name", "")), UiTheme.SIZE_VALUE, UiTheme.LANE_WHITE)
	name.add_theme_font_override("font", UiTheme.font_bold)
	head.add_child(screen.wide(name))
	if owned:
		head.add_child(screen.label("GARAGE_KM", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
		head.add_child(screen.number("%.1f" % economy.km(id), UiTheme.SIZE_BODY))
		var choose := screen.button("GARAGE_SELECTED" if current else "GARAGE_SELECT", BUTTON, UiTheme.PALM_GREEN)
		choose.name = "Select_" + id
		choose.disabled = current
		choose.pressed.connect(func() -> void:
			GameSettings.set_value("game/vehicle", id)
			screen.refresh())
		head.add_child(choose)
		for service: Dictionary in economy.services():
			box.add_child(_service_row(economy, id, service))
	else:
		head.add_child(screen.label("GARAGE_PRICE", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
		head.add_child(screen.number(LawHud.format_iqd(economy.price(id)), UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW))
		var buy := screen.button("GARAGE_BUY", BUTTON, UiTheme.TAXI_YELLOW.darkened(0.3))
		buy.name = "Buy_" + id
		buy.disabled = not economy.can_buy(id)
		buy.pressed.connect(func() -> void:
			var purse := Economy.open()
			if purse.buy(id):
				purse.save()
				GameSettings.set_value("game/vehicle", id)
			screen.refresh())
		head.add_child(buy)
		if not economy.can_buy(id):
			box.add_child(screen.label("GARAGE_NOT_ENOUGH", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))


## صف خدمة: اسمها وما بقي لها، سبب الحاجة إليها، وزر الدفع بثمنه.
func _service_row(economy: Economy, vehicle_id: String, service: Dictionary) -> Control:
	var id := str(service.id)
	var due := economy.is_due(vehicle_id, id)
	var line := screen.row()
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -4)
	line.add_child(screen.wide(words))
	var head := screen.row(10)
	words.add_child(head)
	head.add_child(screen.plain(ContentDB.localized(service.get("title", "")), UiTheme.SIZE_BODY, UiTheme.WARNING_RED if due else UiTheme.LANE_WHITE, true))
	if due:
		head.add_child(screen.label("GARAGE_DUE", UiTheme.SIZE_SMALL, UiTheme.WARNING_RED, true))
		head.add_child(screen.number("+%d%%" % int(service.get("overdue_fuel_percent", 0)), UiTheme.SIZE_SMALL, UiTheme.WARNING_RED))
	else:
		head.add_child(screen.label("GARAGE_KM_LEFT", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
		head.add_child(screen.number("%.1f" % economy.km_left(vehicle_id, id), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	words.add_child(screen.text(ContentDB.localized(service.get("why", "")), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	var cost := screen.number(LawHud.format_iqd(int(service.get("price_iqd", 0))), UiTheme.SIZE_BODY, UiTheme.TAXI_YELLOW)
	cost.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(cost)
	var pay := screen.button("GARAGE_PAY", Vector2(200, 64), UiTheme.PALM_GREEN if due else UiTheme.ASPHALT_LIGHT)
	pay.name = "Pay_%s_%s" % [vehicle_id, id]
	pay.disabled = not economy.can_pay_service(vehicle_id, id)
	pay.pressed.connect(func() -> void:
		var purse := Economy.open()
		if purse.pay_service(vehicle_id, id):
			purse.save()
		screen.refresh())
	line.add_child(pay)
	return line


func _figure(key: String, value: String) -> Control:
	var line := screen.row()
	line.add_child(screen.wide(screen.label(key, UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED)))
	line.add_child(screen.number(value, UiTheme.SIZE_BODY))
	return line
