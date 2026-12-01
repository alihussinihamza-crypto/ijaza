class_name LicenceScreen
extends AcademyScreen
## شاشة التقدّم فوق القائمة: الأكاديمية نفسها (الصنف الأب)، ومعها صفحات المرحلة 6:
## مسار الإجازة والكراج والاختبار العملي والشهادة و«ماذا تفعل لو؟» والتحديات اليومية. كل مجموعة صفحات في ملفها (GaragePages, ExamPages...) وتبني بعناصر هذه الشاشة.
## الرصيد ظاهر في رأس الشاشة دائماً: اللاعب يرى أثر كل درس وكل دفعة.

## قيادة تُطلب من صفحة (مرحلة اختبار، تحدٍّ): الخريطة، وإعدادات يقرؤها مشهد القيادة مرة ثم يمحوها.
signal drive_requested(map_id: String, settings: Dictionary)

## صفحة تُفتح عليها القائمة عند العودة من القيادة (exam, exam_sheet...). تُقرأ مرة وتُمحى.
const OPEN_PAGE_SETTING := "menu/open_page"

var garage: GaragePages
var exam: ExamPages
var path: PathPages
var certificate: CertificatePages
var whatif: WhatIfPages
var challenges: ChallengePages
var theory: TheoryPages

var _wallet: Label


func _init() -> void:
	super()
	garage = GaragePages.new(self)
	exam = ExamPages.new(self)
	path = PathPages.new(self)
	certificate = CertificatePages.new(self)
	whatif = WhatIfPages.new(self)
	challenges = ChallengePages.new(self)
	theory = TheoryPages.new(self)


func _ready() -> void:
	super()
	var header := _title.get_parent()
	var purse := HBoxContainer.new()
	purse.add_theme_constant_override("separation", 10)
	header.add_child(purse)
	header.move_child(purse, 1)
	purse.add_child(_label("WALLET_BALANCE", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	_wallet = number("", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW)
	purse.add_child(_wallet)


func open_garage() -> void:
	open_page(garage.page_home)


func open_exam() -> void:
	open_page(exam.page_home)


func open_path() -> void:
	open_page(path.page_home)


func open_challenges() -> void:
	open_page(challenges.page_home)


## يفتح الشاشة على صفحة وحدة (من اقتراحات سجل السائق).
func open_unit(unit: Dictionary) -> void:
	open_page(unit_page(unit))


## صفحة الوحدة في الأكاديمية (دروسها وأسئلتها ومهمتها).
func unit_page(unit: Dictionary) -> Callable:
	return _page_unit.bind(unit)


## صفحة الاختبار النظري التجريبي: من دليل الاختبار الرسمي إن وُجد، وإلا من بنك اللعبة.
func theory_page() -> Callable:
	return theory.page_exam_intro if TheoryCourse.available() else _page_exam_intro


func open_theory() -> void:
	open_page(theory.page_home)


## «معرض الشواخص» في دليل السائق صار موسوعة العلامات المرورية حين تكون بياناتها موجودة.
func _page_signs() -> void:
	if TheoryLessons.available():
		theory.signs.clear_search()
		theory.signs.page_home()
	else:
		super()


## يفتح الصفحة المسماة (من OPEN_PAGE_SETTING). اسم مجهول يفتح الأكاديمية.
func open_named(page: String) -> void:
	match page:
		"exam":
			open_exam()
		"exam_sheet":
			open_exam()
			_push(exam.page_sheet)
		"garage":
			open_garage()
		"path":
			open_path()
		"what_if":
			open_page(whatif.page_intro)
		"challenges":
			open_challenges()
		"theory":
			open_theory()
		_:
			open()


func _extend_home() -> void:
	if TheoryCourse.available():
		# زر الاختبار القديم (من بنك اللعبة) يفتح اختبار الدليل: اختبار نظري واحد يفتح خطوة المسار والشهادة.
		for node in _content.find_children("*", "Button", true, false):
			if (node as Button).text == tr("ACADEMY_EXAM"):
				for connection in (node as Button).pressed.get_connections():
					(node as Button).pressed.disconnect(connection.callable)
				(node as Button).text = tr("THEORY_EXAM")
				(node as Button).pressed.connect(_push.bind(theory.page_exam_intro))
		# الدورة النظرية الرسمية أول ما في الأكاديمية: رجل المرور يرحّب ويدلّ عليها.
		var course := _entry(tr("THEORY_TITLE"), "", UiTheme.PALM_GREEN.darkened(0.15))
		course.name = "TheoryCourse"
		course.pressed.connect(_push.bind(theory.page_home))
		_content.add_child(course)
		_content.move_child(course, 0)
		if TheoryLessons.available():
			# موسوعة العلامات بجانب الدورة: كل علامة في الدليل وفي شوارع اللعبة.
			var book := _entry(tr("SIGNBOOK_TITLE"), "", UiTheme.TAXI_YELLOW.darkened(0.5))
			book.name = "SignBookHome"
			book.pressed.connect(theory.signs.start)
			_content.add_child(book)
			_content.move_child(book, 1)
		var host := OfficerPortrait.new("bust", "wave")
		host.custom_minimum_size = Vector2(180, 230)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 16)
		line.add_child(host)
		var words := _text(tr("THEORY_HOME_HELLO"), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(words)
		_content.add_child(line)
		_content.move_child(line, 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_content.add_child(row)
	var practical := _entry(tr("EXAM_PRACTICAL"), tr("EXAM_PASSED") if progress.practical_passed() else "",
		UiTheme.PALM_GREEN if progress.practical_passed() else UiTheme.ASPHALT_LIGHT)
	practical.name = "PracticalExam"
	practical.pressed.connect(_push.bind(exam.page_home))
	row.add_child(practical)
	var danger := _entry(tr("WHATIF_TITLE"), "", UiTheme.ASPHALT_LIGHT)
	danger.name = "WhatIf"
	danger.pressed.connect(_push.bind(whatif.page_intro))
	row.add_child(danger)


## يفتح الشاشة على صفحة بعينها. الرجوع منها يغلق الشاشة.
func open_page(page: Callable) -> void:
	progress = AcademyProgress.load_saved()
	_stack.clear()
	visible = true
	_push(page)


func _render() -> void:
	# صفحة «ماذا تفعل لو؟» تشعل عدّها حين تُرسم: أي صفحة غيرها تطفئه.
	whatif.live = false
	theory.live = false
	super()
	refresh_wallet()


func go_back() -> void:
	whatif.live = false
	theory.live = false
	super()


func _process(delta: float) -> void:
	super(delta)
	if visible:
		whatif.process(delta)
		theory.process(delta)


func refresh_wallet() -> void:
	if _wallet != null:
		_wallet.text = LawHud.format_iqd(Economy.open().balance())


# --- ما تبني به صفحات الملفات الأخرى ------------------------------------------

## مكافأة تُدفع مرة واحدة لكل مفتاح. تعيد ما دُفع.
func reward(kind: String, key: String) -> int:
	return _reward(kind, key)


func reward_line(amount: int) -> Control:
	return _reward_line(amount)


## يُنزل الصفحة حتى يظهر هذا العنصر (زر «التالي» تحت الشرح).
func reveal(control: Control) -> void:
	_reveal.call_deferred(control)


func set_title(text: String) -> void:
	_title.text = text


## ساعة الاختبار في رأس الشاشة ("" تخفيها).
func set_clock(text: String) -> void:
	_exam_clock.text = text


func add(control: Control) -> Control:
	_content.add_child(control)
	return control


## عنصر في الشريط الثابت تحت الصفحة.
func footer(control: Control) -> Control:
	_footer.add_child(control)
	return control


func push(page: Callable) -> void:
	_push(page)


func replace(page: Callable) -> void:
	_replace(page)


func refresh() -> void:
	_render()


func label(key: String, font_size: int, font_color: Color, bold: bool = false) -> Label:
	return _label(key, font_size, font_color, bold)


func text(content: String, font_size: int, font_color: Color) -> Label:
	return _text(content, font_size, font_color)


## نص قصير من المحتوى في سطر واحد (لا يلتفّ): لعناوين الصفوف بجانب أرقامها.
func plain(content: String, font_size: int, font_color: Color, bold: bool = false) -> Label:
	var result := _label(content, font_size, font_color, bold)
	result.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return result


## زر في صف: لا يتمدد على ارتفاع الصف.
func button(key: String, minimum: Vector2, tint: Color = UiTheme.SIGN_BLUE) -> Button:
	var result := _button(key, minimum, tint)
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return result


func entry(caption: String, status: String, tint: Color) -> Button:
	return _entry(caption, status, tint)


## رقم أو قيمة لاتينية في عنصر يسار-يمين: لا يختلّ ترتيبه داخل العربية.
func number(value: String, font_size: int, font_color: Color = UiTheme.LANE_WHITE) -> Label:
	var result := _label(value, font_size, font_color, true)
	result.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	result.layout_direction = Control.LAYOUT_DIRECTION_LTR
	result.text_direction = Control.TEXT_DIRECTION_LTR
	return result


## بطاقة بعمود داخلها. تعيد العمود، والبطاقة أبوه.
func card(tint: Color = UiTheme.ASPHALT, separation: int = 6) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _entry_style(tint))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	panel.add_child(box)
	return box


func row(separation: int = 14) -> HBoxContainer:
	var result := HBoxContainer.new()
	result.add_theme_constant_override("separation", separation)
	return result


## نص يملأ ما بقي من الصف.
func wide(control: Control) -> Control:
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return control
