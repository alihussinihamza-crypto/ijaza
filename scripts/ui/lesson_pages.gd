class_name LessonPages
extends RefCounted
## دروس الدورة النظرية شريحة شريحة (القرار 200): رجل المرور بجانب كل شريحة يشرح، والنص قصير يُقرأ دون تمرير،
## والرسوم بجانبه، وتحته «تذكّر». أزرار السابق والتالي ونقاط التقدّم في الشريط الثابت تحت الصفحة.
## آخر شريحة تسجّل الدرس مقروءاً وتنتقل إلى الدرس التالي، وبعد آخر درس صفحة «أتممت الدروس» وزر أسئلة التحقق.

const OFFICER := Vector2(170, 230)
const ART := 190
const NARROW_ART := 130
## عرض الشاشة الذي تقف فيه رسوم الشريحة بجانب نصها (الهاتف 1600 وما فوق).
const WIDE_SCREEN := 1500.0
const POINT_ART := 120
const PICTURE_ART := 170
const DOTS_MAX := 16
const TEXT_SIZE := 30
const DOT := 14

var screen: LicenceScreen
var theory: TheoryPages
var _officer: OfficerPortrait


func _init(owner_screen: LicenceScreen, pages: TheoryPages) -> void:
	screen = owner_screen
	theory = pages


func page_lesson(chapter_id: String, lesson_index: int, slide_index: int) -> void:
	var lessons := TheoryLessons.lessons(chapter_id)
	var lesson: Dictionary = lessons[lesson_index]
	var slides: Array = lesson.get("slides", [])
	var slide: Dictionary = slides[slide_index]
	screen.set_title(ContentDB.localized(lesson.title))
	var place := screen.row(10)
	screen.add(place)
	place.add_child(screen.number("%d / %d" % [lesson_index + 1, lessons.size()], UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	place.add_child(screen.plain(screen.tr("THEORY_LESSON_IN") + " " + ContentDB.localized(TheoryCourse.chapter(chapter_id).get("title", "")),
		UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	var body := screen.row(22)
	body.name = "Slide"
	screen.add(body)
	body.add_child(_officer_for(str(slide.get("motion", "talk"))))
	var card := screen.card(UiTheme.ASPHALT, 12)
	var panel := card.get_parent() as Control
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(panel)
	match str(slide.get("kind", "text")):
		"points":
			_points(card, slide)
		"pictures":
			_pictures(card, slide)
		_:
			_text_slide(card, slide)
	_navigation(chapter_id, lesson_index, slide_index, slides.size())


# --- أنواع الشرائح -------------------------------------------------------------------

func _text_slide(card: VBoxContainer, slide: Dictionary) -> void:
	var top := screen.row(22)
	card.add_child(top)
	# شاشة أضيق من الهاتف (1280): الرسوم تحت النص لا بجانبه، وإلا صار النص عموداً ضيقاً طويلاً.
	var wide := screen.size.x >= WIDE_SCREEN
	var words := screen.text(ContentDB.localized(slide.text), TEXT_SIZE if wide else TEXT_SIZE - 2, UiTheme.LANE_WHITE)
	words.name = "SlideText"
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(screen.wide(words))
	var art: Array = slide.get("art", [])
	if not art.is_empty():
		var pictures := screen.row(14)
		pictures.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if wide:
			top.add_child(pictures)
		else:
			card.add_child(pictures)
		for item: Dictionary in art:
			var caption := screen.text(ContentDB.localized(item.caption), UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW)
			var tile: BoxContainer = VBoxContainer.new() if wide else HBoxContainer.new()
			tile.add_theme_constant_override("separation", 4 if wide else 10)
			if wide:
				tile.custom_minimum_size = Vector2(ART, 0)
				caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				caption.custom_minimum_size = Vector2(ART, 0)
			else:
				tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tile.add_child(theory.art(str(item.image), ART if wide else NARROW_ART))
			tile.add_child(caption)
			pictures.add_child(tile)
	if slide.has("remember"):
		card.add_child(_remember(ContentDB.localized(slide.remember)))


func _points(card: VBoxContainer, slide: Dictionary) -> void:
	card.add_child(screen.label("THEORY_POINTS_TITLE", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
	for point: Dictionary in slide.get("points", []):
		var line := screen.row(16)
		card.add_child(line)
		var mark := screen.plain("●", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW)
		mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line.add_child(mark)
		if point.has("image"):
			line.add_child(theory.art(str(point.image), POINT_ART))
		line.add_child(screen.wide(_point_words(point)))


func _pictures(card: VBoxContainer, slide: Dictionary) -> void:
	card.add_child(screen.label("THEORY_PICTURES_TITLE", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
	# على الهاتف رسمان متجاوران، وعلى شاشة أضيق واحد تحت الآخر.
	var wide := screen.size.x >= WIDE_SCREEN
	var row: BoxContainer = screen.row(18) if wide else VBoxContainer.new()
	card.add_child(row)
	for point: Dictionary in slide.get("points", []):
		var box := screen.card(UiTheme.ASPHALT_DARK, 8)
		row.add_child(box.get_parent())
		var line := screen.row(14)
		box.add_child(line)
		line.add_child(theory.art(str(point.image), PICTURE_ART if wide else NARROW_ART))
		line.add_child(screen.wide(_point_words(point)))


## سطر النقطة الأصفر، وشرحها القصير تحته. زر «الشرح الكامل» بجانب السطر حين حُذف من الشرح ما يخص القانون أو المبلغ.
func _point_words(point: Dictionary) -> VBoxContainer:
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 2)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var head := screen.row(12)
	words.add_child(head)
	head.add_child(screen.wide(screen.text(ContentDB.localized(point.key), UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW)))
	if point.has("more"):
		# الشرح الكامل (وفيه ما يقوله القانون حين يختلف عن الدليل) في بطاقة السؤال.
		var more := screen.button("THEORY_MORE", Vector2(0, 50), UiTheme.ASPHALT_LIGHT)
		more.name = "More_" + str(point.more)
		more.add_theme_font_size_override("font_size", UiTheme.SIZE_SMALL)
		more.pressed.connect(screen.push.bind(theory.page_card.bind(str(point.more))))
		head.add_child(more)
	if ContentDB.localized(point.get("text", "")) != "":
		words.add_child(screen.text(ContentDB.localized(point.text), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
	return words


func _remember(words: String) -> Control:
	var box := screen.card(UiTheme.TAXI_YELLOW.darkened(0.62), 2)
	var line := screen.row(12)
	box.add_child(line)
	line.add_child(screen.label("THEORY_REMEMBER", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
	var text := screen.text(words, UiTheme.SIZE_VALUE, UiTheme.LANE_WHITE)
	text.name = "Remember"
	line.add_child(screen.wide(text))
	return box.get_parent()


# --- التنقل ----------------------------------------------------------------------

func _navigation(chapter_id: String, lesson_index: int, slide_index: int, count: int) -> void:
	var previous := screen.button("ACADEMY_PREVIOUS", Vector2(220, AcademyScreen.TOUCH))
	previous.name = "SlidePrevious"
	previous.disabled = slide_index == 0 and lesson_index == 0
	if slide_index > 0:
		previous.pressed.connect(screen.replace.bind(page_lesson.bind(chapter_id, lesson_index, slide_index - 1)))
	else:
		# من أول شريحة إلى آخر شريحة في الدرس السابق.
		var before := TheoryLessons.slides(chapter_id, lesson_index - 1).size()
		previous.pressed.connect(screen.replace.bind(page_lesson.bind(chapter_id, lesson_index - 1, maxi(before - 1, 0))))
	screen.footer(previous)
	screen.footer(_dots(slide_index, count))
	var last := slide_index == count - 1
	var forward := screen.button("ACADEMY_FINISH_LESSON" if last else "ACADEMY_NEXT", Vector2(260, AcademyScreen.TOUCH), UiTheme.PALM_GREEN)
	forward.name = "SlideNext"
	if last:
		forward.pressed.connect(finish_lesson.bind(chapter_id, lesson_index))
	else:
		forward.pressed.connect(screen.replace.bind(page_lesson.bind(chapter_id, lesson_index, slide_index + 1)))
	screen.footer(forward)


## نقطة لكل شريحة: المقروءة ممتلئة، والحالية أكبر. درس طويل جداً يعرض رقماً بدلها.
func _dots(index: int, count: int) -> Control:
	var holder := CenterContainer.new()
	holder.name = "SlideDots"
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if count > DOTS_MAX:
		holder.add_child(screen.number("%d / %d" % [index + 1, count], UiTheme.SIZE_VALUE, UiTheme.TEXT_MUTED))
		return holder
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	# النقاط تتقدم مع اتجاه القراءة (من اليمين بالعربية).
	holder.add_child(row)
	for number in count:
		var dot := Panel.new()
		var side := DOT + (8 if number == index else 0)
		dot.custom_minimum_size = Vector2(side, side)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(side)
		style.bg_color = UiTheme.TAXI_YELLOW if number <= index else UiTheme.ASPHALT_LIGHT
		dot.add_theme_stylebox_override("panel", style)
		row.add_child(dot)
	return holder


## آخر شريحة: الدرس مقروء (ومكافأته مرة واحدة)، ثم الدرس التالي أو صفحة «أتممت الدروس».
func finish_lesson(chapter_id: String, lesson_index: int) -> void:
	var lessons := TheoryLessons.lessons(chapter_id)
	var lesson_id := str(lessons[lesson_index].id)
	screen.progress.mark_theory_lesson(lesson_id)
	screen.reward("lesson", "theory_" + lesson_id)
	screen.refresh_wallet()
	if lesson_index + 1 < lessons.size():
		screen.replace(page_lesson.bind(chapter_id, lesson_index + 1, 0))
	else:
		screen.replace(page_chapter_read.bind(chapter_id))


## بعد آخر درس في الفصل: رجل المرور يهنّئ ويدلّ على أسئلة التحقق.
func page_chapter_read(chapter_id: String) -> void:
	screen.set_title(ContentDB.localized(TheoryCourse.chapter(chapter_id).get("title", "")))
	var all_done := TheoryLessons.all_read(screen.progress.theory)
	theory.officer_says(screen.tr("THEORY_CHAPTER_READ") + ("\n" + screen.tr("THEORY_ALL_READ") if all_done else ""), "wave", TheoryPages.PORTRAIT)
	var check := theory.practice_button(chapter_id)
	screen.add(check)
	var back := screen.button("THEORY_BACK_TO_CHAPTER", Vector2(380, AcademyScreen.TOUCH))
	back.name = "BackToChapter"
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(screen.go_back)
	screen.add(back)


## رجل مرور واحد يرافق الدرس كله: لا يُبنى عالمه ونموذجه من جديد مع كل شريحة.
func _officer_for(motion: String) -> OfficerPortrait:
	if _officer == null or not is_instance_valid(_officer):
		_officer = OfficerPortrait.new("bust", motion)
		_officer.name = "LessonOfficer"
		_officer.custom_minimum_size = OFFICER
		_officer.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	else:
		if _officer.get_parent() != null:
			_officer.get_parent().remove_child(_officer)
		_officer.play.call_deferred(motion)
	return _officer
