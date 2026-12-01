class_name PathPages
extends RefCounted
## مسار الإجازة في القائمة: المراحل الخمس بحالتها ونجومها، «ما التالي؟» في أعلى الصفحة،
## وصفحة لكل مرحلة تعرض وحداتها (والاختبارين في المرحلة الأخيرة). الضغط على وحدة يفتح صفحتها في الأكاديمية.

const GOOD := Color("5fc27e")

var screen: LicenceScreen


func _init(owner_screen: LicenceScreen) -> void:
	screen = owner_screen


func page_home() -> void:
	var progress := screen.progress
	screen.set_title(screen.tr("PATH_TITLE"))
	_next_card(progress)
	var number := 0
	for stage: Dictionary in LicencePath.stages():
		number += 1
		var open_now := LicencePath.stage_unlocked(stage, progress)
		var done := LicencePath.stage_complete(stage, progress)
		# المرحلة الأخيرة تُفتح دائماً: اختباراها مفتوحان لمن أراد أن يجرّب نفسه، ووحدتها تنتظر دورها.
		var enterable := open_now or bool(stage.get("exams", false))
		var tint := UiTheme.PALM_GREEN if done else (UiTheme.SIGN_BLUE if open_now else (UiTheme.ASPHALT_LIGHT if enterable else UiTheme.ASPHALT))
		var card := screen.button("", Vector2(0, 92), tint)
		card.name = "Stage_" + str(stage.id)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.disabled = not enterable
		card.pressed.connect(screen.push.bind(page_stage.bind(stage)))
		screen.add(card)
		var line := screen.row(16)
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.offset_left = 20
		line.offset_right = -20
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(line)
		var badge := screen.number(str(number), UiTheme.SIZE_HEADING, UiTheme.TAXI_YELLOW)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(badge)
		var name := screen.plain(ContentDB.localized(stage.get("title", "")), UiTheme.SIZE_VALUE, UiTheme.LANE_WHITE, true)
		name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(screen.wide(name))
		var status := screen.label(_stage_status(stage, progress, open_now, done), UiTheme.SIZE_SMALL, UiTheme.LANE_WHITE if open_now else UiTheme.TEXT_MUTED)
		status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(status)
		var stars := LicencePath.stage_stars(stage, progress)
		var count := screen.number("%d / %d" % [stars[0], stars[1]], UiTheme.SIZE_BODY, UiTheme.TAXI_YELLOW)
		count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(count)
		line.add_child(StarRow.new(1, 26.0, 1))


func _stage_status(stage: Dictionary, progress: AcademyProgress, open_now: bool, done: bool) -> String:
	if done:
		return "PATH_STAGE_DONE"
	if not open_now:
		return "PATH_STAGE_EXAMS_OPEN" if bool(stage.get("exams", false)) else "PATH_STAGE_LOCKED"
	return screen.tr("PATH_STAGE_UNITS") % [LicencePath.units_done(stage, progress), LicencePath.stage_units(stage).size()]


## «ما التالي؟»: الخطوة التالية في المسار وزر يأخذ اللاعب إليها.
func _next_card(progress: AcademyProgress) -> void:
	var step := LicencePath.next_step(progress)
	var box := screen.card(UiTheme.TAXI_YELLOW.darkened(0.55))
	screen.add(box.get_parent())
	var line := screen.row()
	box.add_child(line)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -6)
	line.add_child(screen.wide(words))
	words.add_child(screen.label("PATH_NEXT", UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW, true))
	words.add_child(screen.text(next_text(step), UiTheme.SIZE_VALUE, UiTheme.LANE_WHITE))
	if step.kind == LicencePath.NEXT_DONE:
		return
	var go := screen.button("PATH_GO", Vector2(240, AcademyScreen.TOUCH), UiTheme.PALM_GREEN)
	go.name = "PathGo"
	go.pressed.connect(func() -> void: open_step(step))
	line.add_child(go)


func next_text(step: Dictionary) -> String:
	match str(step.kind):
		LicencePath.NEXT_LESSON:
			return screen.tr("PATH_NEXT_LESSON") % ContentDB.localized(step.lesson.get("title", ""))
		LicencePath.NEXT_QUIZ:
			return screen.tr("PATH_NEXT_QUIZ") % ContentDB.localized(step.unit.get("title", ""))
		LicencePath.NEXT_MISSION:
			var mission := ContentDB.find_record("missions", str(step.unit.get("mission", "")))
			return screen.tr("PATH_NEXT_MISSION") % ContentDB.localized(mission.get("title", ""))
		LicencePath.NEXT_THEORY:
			return screen.tr("PATH_NEXT_THEORY")
		LicencePath.NEXT_PRACTICAL:
			return screen.tr("PATH_NEXT_PRACTICAL")
		LicencePath.NEXT_CERTIFICATE:
			return screen.tr("PATH_NEXT_CERTIFICATE")
	return screen.tr("PATH_NEXT_DONE")


func open_step(step: Dictionary) -> void:
	match str(step.kind):
		LicencePath.NEXT_LESSON, LicencePath.NEXT_QUIZ, LicencePath.NEXT_MISSION:
			screen.push(screen.unit_page(step.unit))
		LicencePath.NEXT_THEORY:
			screen.push(screen.theory_page())
		LicencePath.NEXT_PRACTICAL:
			screen.push(screen.exam.page_home)
		LicencePath.NEXT_CERTIFICATE:
			screen.push(screen.certificate.page_home)


func page_stage(stage: Dictionary) -> void:
	var progress := screen.progress
	var order := LicencePath.ordered_units()
	screen.set_title(ContentDB.localized(stage.get("title", "")))
	screen.add(screen.text(ContentDB.localized(stage.get("summary", "")), UiTheme.SIZE_BODY, UiTheme.TEXT_MUTED))
	for unit: Dictionary in LicencePath.stage_units(stage):
		var open_now := progress.unit_unlocked(unit, order)
		var done := progress.unit_complete(unit)
		var entry := screen.button("", Vector2(0, AcademyScreen.TOUCH), UiTheme.PALM_GREEN if done else (UiTheme.SIGN_BLUE if open_now else UiTheme.ASPHALT))
		entry.name = "Unit_" + str(unit.id)
		entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.disabled = not open_now
		entry.pressed.connect(screen.push.bind(screen.unit_page(unit)))
		screen.add(entry)
		var line := screen.row(16)
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.offset_left = 20
		line.offset_right = -20
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		entry.add_child(line)
		var name := screen.plain(screen.tr("ACADEMY_UNIT") % int(unit.number) + "  " + ContentDB.localized(unit.title), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE, true)
		name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name.clip_text = true
		line.add_child(screen.wide(name))
		var status := "ACADEMY_UNIT_DONE" if done else ("ACADEMY_LOCKED" if not open_now else "")
		if status.is_empty():
			var read := screen.number("%d / %d" % [progress.lessons_read(unit), (unit.lessons as Array).size()], UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED)
			read.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.add_child(read)
		else:
			var word := screen.label(status, UiTheme.SIZE_SMALL, UiTheme.LANE_WHITE if done else UiTheme.TEXT_MUTED)
			word.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.add_child(word)
		line.add_child(StarRow.new(progress.stars(str(unit.get("mission", "")))))
	if bool(stage.get("exams", false)):
		_exam_entries(progress)


## المرحلة الأخيرة: الاختباران التدريبيان. مفتوحان دائماً، ومن اجتازهما نال الشهادة.
func _exam_entries(progress: AcademyProgress) -> void:
	screen.add(screen.text(screen.tr("PATH_EXAMS_NOTE"), UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW))
	var theory := screen.entry(screen.tr("ACADEMY_EXAM"), screen.tr("EXAM_PASSED") if progress.theory_passed() else "",
		UiTheme.PALM_GREEN if progress.theory_passed() else UiTheme.ASPHALT_LIGHT)
	theory.name = "PathTheory"
	theory.pressed.connect(screen.push.bind(screen.theory_page()))
	screen.add(theory)
	var practical := screen.entry(screen.tr("EXAM_PRACTICAL"), screen.tr("EXAM_PASSED") if progress.practical_passed() else "",
		UiTheme.PALM_GREEN if progress.practical_passed() else UiTheme.ASPHALT_LIGHT)
	practical.name = "PathPractical"
	practical.pressed.connect(screen.push.bind(screen.exam.page_home))
	screen.add(practical)
	var unlocked := LicencePath.certificate_unlocked(progress)
	var paper := screen.entry(screen.tr("CERT_TITLE"), "" if unlocked else screen.tr("CERT_NEEDS_EXAMS"),
		UiTheme.TAXI_YELLOW.darkened(0.3) if unlocked else UiTheme.ASPHALT)
	paper.name = "PathCertificate"
	paper.pressed.connect(screen.push.bind(screen.certificate.page_home))
	screen.add(paper)
