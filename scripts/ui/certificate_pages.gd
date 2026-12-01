class_name CertificatePages
extends RefCounted
## شهادة إتمام التدريب: تُفتح باجتياز الاختبارين التدريبيين، يكتب اللاعب اسمه (يبقى على الجهاز)، ثم تُعرض.
## شكلها بعيد عمداً عن أي وثيقة رسمية: ورقة عريضة بلون الورق وإطار من خطوط المسار، بلا صورة ولا رقم ولا شعار،
## وعليها سطر صريح أنها شهادة داخل اللعبة وليست وثيقة رسمية.

const PAPER := Color("f4efe2")
const INK := Color("1e2125")
const INK_SOFT := Color("5a5f68")
const NAME_LIMIT := 40

var screen: LicenceScreen


## إطار الشهادة: خط مسار متقطع حول الورقة، كالعلامة الأرضية. رسم لا شعار.
class LaneFrame:
	extends Control

	const DASH := 34.0
	const GAP := 20.0
	## الإطار ابن الورقة فيقع داخل حشوتها: يُرسم خارج مستطيله، في الحشوة، حتى لا يلامس النص.
	const INSET := -22.0
	const WIDTH := 6.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var box := Rect2(Vector2(INSET, INSET), size - Vector2(INSET, INSET) * 2.0)
		var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
		for side in 4:
			var from: Vector2 = corners[side]
			var to: Vector2 = corners[(side + 1) % 4]
			var length := from.distance_to(to)
			var along := (to - from) / length
			var at := 0.0
			while at < length:
				draw_line(from + along * at, from + along * minf(at + DASH, length), UiTheme.TAXI_YELLOW.darkened(0.1), WIDTH)
				at += DASH + GAP


func _init(owner_screen: LicenceScreen) -> void:
	screen = owner_screen


func page_home() -> void:
	var progress := screen.progress
	screen.set_title(screen.tr("CERT_TITLE"))
	if not LicencePath.certificate_unlocked(progress):
		_page_locked(progress)
	elif progress.certificate.is_empty():
		_page_name("")
	else:
		_page_certificate()


## الشهادة مقفلة: ما المطلوب، وما تحقق منه.
func _page_locked(progress: AcademyProgress) -> void:
	screen.add(screen.text(screen.tr("CERT_LOCKED"), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
	for entry: Array in [["ACADEMY_EXAM", progress.theory_passed(), screen.theory_page()], ["EXAM_PRACTICAL", progress.practical_passed(), screen.exam.page_home]]:
		var passed: bool = entry[1]
		var line := screen.entry(screen.tr(entry[0]), screen.tr("EXAM_PASSED") if passed else screen.tr("EXAM_NOT_PASSED"),
			UiTheme.PALM_GREEN if passed else UiTheme.ASPHALT_LIGHT)
		line.pressed.connect(screen.push.bind(entry[2]))
		screen.add(line)


## اللاعب يكتب اسمه كما يريده على الشهادة. الاسم يُحفظ على الجهاز فقط.
func _page_name(current: String) -> void:
	screen.add(screen.text(screen.tr("CERT_ASK_NAME"), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
	var field := LineEdit.new()
	field.name = "CertificateName"
	field.text = current
	field.max_length = NAME_LIMIT
	field.placeholder_text = screen.tr("CERT_NAME_PLACEHOLDER")
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.custom_minimum_size = Vector2(720, 84)
	field.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	field.add_theme_font_size_override("font_size", UiTheme.SIZE_HEADING)
	screen.add(field)
	screen.add(screen.text(screen.tr("CERT_NAME_LOCAL"), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	var issue := screen.button("CERT_ISSUE", Vector2(380, AcademyScreen.TOUCH), UiTheme.PALM_GREEN)
	issue.name = "CertificateIssue"
	issue.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	issue.disabled = current.strip_edges().is_empty()
	field.text_changed.connect(func(typed: String) -> void: issue.disabled = typed.strip_edges().is_empty())
	issue.pressed.connect(func() -> void: issue_to(field.text))
	field.text_submitted.connect(issue_to)
	screen.add(issue)


## يصدر الشهادة بهذا الاسم ويعرضها. اسم فارغ لا يصدر شيئاً.
func issue_to(name: String) -> void:
	var clean := name.strip_edges().left(NAME_LIMIT)
	if clean.is_empty() or not LicencePath.certificate_unlocked(screen.progress):
		return
	var issued := str(screen.progress.certificate.get("date", ""))
	screen.progress.certificate = {"name": clean, "date": issued if not issued.is_empty() else Time.get_date_string_from_system()}
	screen.progress.save()
	screen.replace(page_home)


func _page_certificate() -> void:
	var progress := screen.progress
	var paper := PanelContainer.new()
	paper.name = "Certificate"
	paper.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER
	style.set_corner_radius_all(6)
	style.set_content_margin_all(40)
	style.content_margin_top = 34
	style.content_margin_bottom = 34
	paper.add_theme_stylebox_override("panel", style)
	paper.custom_minimum_size = Vector2(1100, 0)
	paper.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	screen.add(paper)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	paper.add_child(box)
	paper.add_child(LaneFrame.new())
	box.add_child(_line(screen.tr("APP_TITLE") + "  ·  " + screen.tr("APP_SUBTITLE"), UiTheme.SIZE_SMALL, INK_SOFT, false))
	box.add_child(_line(screen.tr("CERT_TITLE"), 46, INK, true))
	box.add_child(_line(screen.tr("CERT_BODY_BEFORE"), UiTheme.SIZE_BODY, INK_SOFT, false))
	var name := _line(str(progress.certificate.get("name", "")), 50, UiTheme.SIGN_BLUE_DARK, true)
	name.name = "CertificateHolder"
	box.add_child(name)
	box.add_child(_line(screen.tr("CERT_BODY_AFTER"), UiTheme.SIZE_BODY, INK, false))
	var figures := HBoxContainer.new()
	figures.alignment = BoxContainer.ALIGNMENT_CENTER
	figures.add_theme_constant_override("separation", 46)
	box.add_child(figures)
	var theory := _best_theory(progress)
	figures.add_child(_figure("CERT_THEORY", "%d / %d" % [theory[0], theory[1]]))
	figures.add_child(_figure("CERT_PRACTICAL", "%d%%" % roundi(progress.practical_best())))
	figures.add_child(_figure("CERT_DATE", str(progress.certificate.get("date", ""))))
	var stars := 0
	var possible := 0
	for stage: Dictionary in LicencePath.stages():
		var counted := LicencePath.stage_stars(stage, progress)
		stars += int(counted[0])
		possible += int(counted[1])
	figures.add_child(_figure("CERT_STARS", "%d / %d" % [stars, possible]))
	var notice := _line(screen.tr("CERT_NOT_OFFICIAL"), UiTheme.SIZE_BODY, UiTheme.WARNING_RED.darkened(0.25), true)
	notice.name = "CertificateNotice"
	box.add_child(notice)
	var rename := screen.button("CERT_RENAME", Vector2(300, AcademyScreen.TOUCH), UiTheme.ASPHALT_LIGHT)
	rename.name = "CertificateRename"
	rename.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rename.pressed.connect(screen.replace.bind(_page_rename))
	screen.add(rename)


func _page_rename() -> void:
	screen.set_title(screen.tr("CERT_TITLE"))
	_page_name(str(screen.progress.certificate.get("name", "")))


## أحسن نتيجة في اختبار نظري ناجح: [الصحيح، المجموع].
func _best_theory(progress: AcademyProgress) -> Array:
	var best := [0, 0]
	for entry: Dictionary in progress.exams:
		if bool(entry.get("passed", false)) and int(entry.get("score", 0)) >= int(best[0]):
			best = [int(entry.get("score", 0)), int(entry.get("total", 0))]
	return best


func _line(content: String, font_size: int, ink: Color, bold: bool) -> Label:
	var line := screen.text(content, font_size, ink)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if bold:
		line.add_theme_font_override("font", UiTheme.font_bold)
	return line


func _figure(key: String, value: String) -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", -8)
	var caption := screen.label(key, UiTheme.SIZE_SMALL, INK_SOFT)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(caption)
	var number := screen.number(value, UiTheme.SIZE_VALUE, INK)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(number)
	return column
