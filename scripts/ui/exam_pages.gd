class_name ExamPages
extends RefCounted
## صفحات الاختبار العملي في القائمة: شرحه ومراحله وما أُنجز منها، ثم ورقة التقييم الكاملة بعد نهايته.
## الاختبار من تصميم اللعبة (data/exam.json) ويُقال ذلك على الشاشة: ليس الاختبار الرسمي.

const GOOD := Color("5fc27e")

var screen: LicenceScreen


func _init(owner_screen: LicenceScreen) -> void:
	screen = owner_screen


func page_home() -> void:
	var config := ContentDB.get_doc("exam")
	var progress := screen.progress
	var attempt := progress.practical_attempt()
	var next_id := progress.next_practical_stage()
	screen.set_title(screen.tr("EXAM_PRACTICAL"))
	screen.add(screen.text(screen.tr("EXAM_PRACTICAL_NOTE"), UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW))
	screen.add(screen.text(screen.tr("EXAM_PRACTICAL_HOW"), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
	screen.add(_figure("EXAM_PASS_MARK", "%d%%" % int(config.get("pass_percent", 0))))
	for stage: Dictionary in config.get("stages", []):
		var done := attempt.has(stage.id)
		var box := screen.card(UiTheme.SIGN_BLUE_DARK if stage.id == next_id else UiTheme.ASPHALT)
		screen.add(box.get_parent())
		var head := screen.row()
		box.add_child(head)
		head.add_child(screen.wide(screen.plain(ContentDB.localized(stage.get("title", "")), UiTheme.SIZE_VALUE, UiTheme.LANE_WHITE, true)))
		if done:
			head.add_child(screen.label("EXAM_STAGE_TAKEN", UiTheme.SIZE_SMALL, GOOD, true))
		elif stage.id == next_id and not attempt.is_empty():
			head.add_child(screen.label("EXAM_STAGE_NEXT", UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW, true))
		box.add_child(screen.text(ContentDB.localized(stage.get("brief", "")), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	var buttons := screen.row()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	screen.add(buttons)
	var start := screen.button("EXAM_PRACTICAL_START" if attempt.is_empty() else "EXAM_PRACTICAL_CONTINUE", Vector2(380, AcademyScreen.TOUCH), UiTheme.PALM_GREEN)
	start.name = "ExamStart"
	start.pressed.connect(func() -> void: start_stage(next_id))
	buttons.add_child(start)
	if not attempt.is_empty():
		var again := screen.button("EXAM_PRACTICAL_RESTART", Vector2(300, AcademyScreen.TOUCH), UiTheme.ASPHALT_LIGHT)
		again.name = "ExamRestart"
		again.pressed.connect(func() -> void:
			screen.progress.abandon_practical()
			screen.refresh())
		buttons.add_child(again)
	if not progress.practical_last().is_empty():
		var last := screen.button("EXAM_LAST_SHEET", Vector2(320, AcademyScreen.TOUCH))
		last.name = "ExamLastSheet"
		last.pressed.connect(screen.push.bind(page_sheet))
		buttons.add_child(last)


## يبدأ مرحلة الاختبار: يسجَّل طلبها ليقرأه مشهد القيادة، ثم تُفتح خريطتها.
func start_stage(stage_id: String) -> void:
	var stage := ExamSession.stage_config(stage_id)
	if stage.is_empty():
		return
	screen.drive_requested.emit(str(stage.map), {ExamProctor.SETTING: stage_id})


## ورقة التقييم الكاملة لآخر اختبار: النتيجة، ثم كل مرحلة ببنودها، ثم المخالفات المسجّلة.
func page_sheet() -> void:
	var sheet := screen.progress.practical_last()
	screen.set_title(screen.tr("EXAM_SHEET"))
	if sheet.is_empty():
		screen.add(screen.label("EXAM_SHEET_NONE", UiTheme.SIZE_BODY, UiTheme.TEXT_MUTED))
		return
	var passed := bool(sheet.get("passed", false))
	var head := screen.row(18)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	screen.add(head)
	head.add_child(screen.label("EXAM_PASSED" if passed else "EXAM_NOT_PASSED", 40, GOOD if passed else UiTheme.WARNING_RED, true))
	head.add_child(screen.number("%d%%" % roundi(float(sheet.get("percent", 0.0))), 40, UiTheme.LANE_WHITE))
	var needed := screen.row(10)
	needed.alignment = BoxContainer.ALIGNMENT_CENTER
	screen.add(needed)
	needed.add_child(screen.label("EXAM_PASS_MARK", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	needed.add_child(screen.number("%d%%" % int(ContentDB.get_doc("exam").get("pass_percent", 0)), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	needed.add_child(screen.number(str(sheet.get("date", "")), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	var failed := str(sheet.get("failed", ""))
	if not failed.is_empty():
		var reason := screen.tr("EXAM_FAILED_ACCIDENT")
		var item := _failed_item(sheet, failed)
		if failed == ExamSession.FAIL_VIOLATION:
			reason = screen.tr("EXAM_FAILED_VIOLATION")
		elif failed == ExamSession.FAIL_TASKS:
			reason = screen.tr("EXAM_FAILED_TASKS")
		elif not item.is_empty() and bool(item.get("fail", false)):
			# بند من تعليمات الاختبار يُرسب من يخطئ فيه (القرار 183).
			reason = screen.tr("EXAM_FAILED_ITEM") % ContentDB.localized(item.get("title", ""))
		var why := screen.text(reason, UiTheme.SIZE_BODY, UiTheme.WARNING_RED)
		why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		screen.add(why)
	screen.add(screen.text(screen.tr("EXAM_PRACTICAL_NOTE"), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	var taken := {}
	for result: Dictionary in sheet.get("stages", []):
		taken[str(result.get("stage", ""))] = result
	for stage: Dictionary in ContentDB.get_doc("exam").get("stages", []):
		var box := screen.card()
		screen.add(box.get_parent())
		var title := screen.row()
		box.add_child(title)
		title.add_child(screen.wide(screen.plain(ContentDB.localized(stage.get("title", "")), UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true)))
		if not taken.has(stage.id):
			box.add_child(screen.label("EXAM_STAGE_NOT_TAKEN", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
			continue
		var result: Dictionary = taken[stage.id]
		title.add_child(screen.number("%s / %s" % [_plain(result.get("earned", 0.0)), _plain(result.get("weight", 0.0))], UiTheme.SIZE_VALUE))
		for line: Dictionary in result.get("rows", []):
			# بند بلا وزن (الحادث) لا يُكتب إلا إن وقع.
			if float(line.get("weight", 0.0)) > 0.0 or int(line.get("count", 0)) > 0:
				box.add_child(_sheet_row(_item(stage, str(line.get("id", ""))), line))
		for entry: Dictionary in result.get("violations", []):
			box.add_child(_violation_row(entry))
	var buttons := screen.row()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	screen.add(buttons)
	var again := screen.button("EXAM_PRACTICAL_AGAIN", Vector2(340, AcademyScreen.TOUCH), UiTheme.PALM_GREEN)
	again.pressed.connect(screen.replace.bind(page_home))
	buttons.add_child(again)
	if LicencePath.certificate_unlocked(screen.progress):
		# اجتاز الاختبارين: الشهادة على بعد زر.
		var paper := screen.button("CERT_TITLE", Vector2(380, AcademyScreen.TOUCH), UiTheme.TAXI_YELLOW.darkened(0.3))
		paper.name = "SheetCertificate"
		paper.pressed.connect(screen.push.bind(screen.certificate.page_home))
		buttons.add_child(paper)


## البند الذي أنهى الاختبار فوراً، في المرحلة التي وقع فيها.
func _failed_item(sheet: Dictionary, failed: String) -> Dictionary:
	for result: Dictionary in sheet.get("stages", []):
		if str(result.get("failed", "")) == failed:
			return _item(ExamSession.stage_config(str(result.get("stage", ""))), failed)
	return {}


func _item(stage: Dictionary, item_id: String) -> Dictionary:
	for item: Dictionary in stage.get("items", []):
		if item.get("id") == item_id:
			return item
	return {}


## بند في الورقة: اسمه، ما قيس فيه (ثوانٍ، أمتار، عدد مرات)، وما ناله من وزنه؛ وبند من تعليمات الاختبار
## يُرسب من يخطئ فيه يُكتب بجانبه «سليم» أو «يُرسب».
func _sheet_row(item: Dictionary, line: Dictionary) -> Control:
	var earned := float(line.get("earned", 0.0))
	var weight := float(line.get("weight", 0.0))
	var count := int(line.get("count", 0))
	var passed := bool(line.get("passed", earned >= weight and count == 0))
	var tint := GOOD if passed else (UiTheme.WARNING_RED if earned <= 0.0 or weight <= 0.0 else UiTheme.TAXI_YELLOW)
	var row := screen.row()
	row.add_child(screen.wide(screen.text(ContentDB.localized(item.get("title", "")), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE)))
	var measured := measured_text(item, line)
	if not measured.is_empty():
		row.add_child(screen.plain(measured, UiTheme.SIZE_SMALL, GOOD if passed else UiTheme.WARNING_RED))
	elif count > 0:
		row.add_child(screen.number("×%d" % count, UiTheme.SIZE_BODY, UiTheme.WARNING_RED))
	if bool(item.get("fail", false)):
		row.add_child(screen.label("EXAM_ITEM_OK" if passed else "EXAM_ITEM_FAILS", UiTheme.SIZE_SMALL, tint, true))
	if weight > 0.0:
		var marks := screen.number("%s / %s" % [_plain(earned), _plain(weight)], UiTheme.SIZE_BODY, tint)
		marks.custom_minimum_size = Vector2(110, 0)
		marks.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(marks)
	return row


## ما قيس في البند بجملته من ui.csv (format في البند)، أو نص فارغ. العدّ يُكتب حين يقع فقط،
## والقياس الذي لم يُؤخذ (لم يصل إليه الاختبار) يُكتب «لم يُقَس».
static func measured_text(item: Dictionary, line: Dictionary) -> String:
	var key := str(item.get("format", ""))
	if key.is_empty():
		return ""
	if str(item.get("kind", "")) == "count":
		var count := int(line.get("count", 0))
		return TranslationServer.translate(key) % count if count > 0 else ""
	var value: Variant = line.get("value")
	if value == null:
		return TranslationServer.translate("EXAM_VALUE_NONE")
	var digits := int(item.get("decimals", 1))
	return TranslationServer.translate(key) % (("%." + str(digits) + "f") % float(value))


## مخالفة سُجّلت: عنوانها ومادتها من السجل القانوني كما هما، والوحدة التي تعلّمها من قاعدة الكشف.
func _violation_row(entry: Dictionary) -> Control:
	var rule := _rule(str(entry.get("rule", "")))
	var violation := ContentDB.find_record(str(rule.get("violation_doc", "violations")), str(rule.get("violation_id", "")))
	var row := screen.row()
	var name := ContentDB.localized(violation.get("title", "")) if not violation.is_empty() else screen.tr("EXAM_DRIVE_ENDED")
	row.add_child(screen.wide(screen.text("• " + name, UiTheme.SIZE_SMALL, UiTheme.WARNING_RED if bool(entry.get("grave", false)) else UiTheme.TAXI_YELLOW)))
	if not violation.is_empty():
		row.add_child(screen.plain(screen.tr("GUIDE_ARTICLE") + " " + str(violation.get("article", "")), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	if int(rule.get("unit", 0)) > 0:
		row.add_child(screen.plain(screen.tr("ACADEMY_UNIT") % int(rule.unit), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	return row


func _rule(rule_id: String) -> Dictionary:
	for rule: Dictionary in ContentDB.get_doc("rules").get("records", []):
		if rule.get("id") == rule_id:
			return rule
	return {}


func _figure(key: String, value: String) -> Control:
	var line := screen.row(12)
	line.add_child(screen.label(key, UiTheme.SIZE_BODY, UiTheme.TEXT_MUTED))
	line.add_child(screen.number(value, UiTheme.SIZE_VALUE))
	return line


## رقم بلا كسر إن كان صحيحاً (12 لا 12.0)، وبكسر واحد إن لم يكن.
func _plain(value: Variant) -> String:
	var number := float(value)
	return str(int(number)) if is_equal_approx(number, roundf(number)) else "%.1f" % number
