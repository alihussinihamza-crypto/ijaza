class_name SignBookPages
extends RefCounted
## موسوعة العلامات المرورية (القرار 201): كل رسم علامة وخط ومَوقف في دليل الاختبار، ومعها شواخص شوارع اللعبة،
## مجموعات تُتصفَّح، وبحث بالاسم، وصفحة كبيرة لكل علامة: صورتها، اسمها، معناها، ماذا تفعل، وسؤال الدليل عنها بجوابه.

const TILE := Vector2(210, 250)
const TILE_ICON := 150
const DETAIL_ART := 330
const RESULTS_MAX := 40

var screen: LicenceScreen
var theory: TheoryPages

var _results: HFlowContainer
var _groups: Control
## آخر ما كُتب في البحث: الرجوع من بطاقة علامة يعيد النتائج نفسها.
var _query := ""


func _init(owner_screen: LicenceScreen, pages: TheoryPages) -> void:
	screen = owner_screen
	theory = pages


## يفتح الموسوعة من زرها: بحث فارغ.
func start() -> void:
	_query = ""
	screen.push(page_home)


## من «معرض الشواخص» في دليل السائق: الصفحة تُفتح ببحث فارغ لا ببحث سابق.
func clear_search() -> void:
	_query = ""


func page_home() -> void:
	screen.set_title(screen.tr("SIGNBOOK_TITLE"))
	theory.officer_says(screen.tr("SIGNBOOK_HELLO"), "point", TheoryPages.SMALL_PORTRAIT)
	var search := LineEdit.new()
	search.name = "SignSearch"
	search.placeholder_text = screen.tr("SIGNBOOK_SEARCH")
	search.custom_minimum_size = Vector2(0, AcademyScreen.TOUCH)
	search.add_theme_font_size_override("font_size", UiTheme.SIZE_VALUE)
	search.clear_button_enabled = true
	search.text_changed.connect(show_results)
	screen.add(search)
	_results = HFlowContainer.new()
	_results.name = "SignResults"
	_results.add_theme_constant_override("h_separation", 12)
	_results.add_theme_constant_override("v_separation", 12)
	screen.add(_results)
	var grid := GridContainer.new()
	grid.name = "SignGroups"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	_groups = grid
	screen.add(grid)
	for group: Dictionary in TheoryLessons.groups():
		var items := TheoryLessons.entries(str(group.id))
		if items.is_empty():
			continue
		var button := screen.entry(ContentDB.localized(group.name), str(items.size()), UiTheme.SIGN_BLUE.darkened(0.25))
		button.name = "Group_" + str(group.id)
		button.icon = _texture(str(items[0].image))
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.custom_minimum_size = Vector2(0, 220)
		button.pressed.connect(screen.push.bind(page_group.bind(str(group.id))))
		grid.add_child(button)
	if not _query.is_empty():
		search.text = _query
		show_results(_query)


## نتائج البحث تحت مربعه، والمجموعات تختفي ما دام فيه نص.
func show_results(words: String) -> void:
	_query = words
	if _results == null or not is_instance_valid(_results):
		return
	for child in _results.get_children():
		_results.remove_child(child)
		child.queue_free()
	var searching := not words.strip_edges().is_empty()
	_groups.visible = not searching
	if not searching:
		return
	var found := TheoryLessons.search(words)
	if found.is_empty():
		_results.add_child(screen.label("SIGNBOOK_NONE", UiTheme.SIZE_BODY, UiTheme.TEXT_MUTED))
		return
	for item: Dictionary in found.slice(0, RESULTS_MAX):
		_results.add_child(_tile(item, found))


func page_group(group_id: String) -> void:
	var group := TheoryLessons.group(group_id)
	screen.set_title(ContentDB.localized(group.get("name", "")))
	screen.add(screen.text(ContentDB.localized(group.get("intro", "")), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
	var items := TheoryLessons.entries(group_id)
	for source: String in ["guide", "game"]:
		var part := items.filter(func(item: Dictionary) -> bool: return str(item.source) == source)
		if part.is_empty():
			continue
		screen.add(screen.label("SIGNBOOK_FROM_GUIDE_TITLE" if source == "guide" else "SIGNBOOK_GAME", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
		if source == "game":
			screen.add(screen.text(screen.tr("GUIDE_SIGN_UNVERIFIED"), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 12)
		flow.add_theme_constant_override("v_separation", 12)
		screen.add(flow)
		for item: Dictionary in part:
			flow.add_child(_tile(item, items))


func _tile(item: Dictionary, siblings: Array) -> Button:
	var tile := Button.new()
	tile.name = "Sign_" + str(item.id)
	tile.custom_minimum_size = TILE
	tile.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	tile.text = ContentDB.localized(item.name)
	tile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tile.add_theme_font_size_override("font_size", UiTheme.SIZE_SMALL)
	tile.icon = _texture(str(item.image))
	tile.expand_icon = true
	tile.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tile.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	tile.add_theme_constant_override("icon_max_width", TILE_ICON)
	for state in ["normal", "hover", "pressed", "focus"]:
		tile.add_theme_stylebox_override(state, screen._entry_style(UiTheme.ASPHALT if state == "normal" else UiTheme.ASPHALT_LIGHT))
	tile.pressed.connect(screen.push.bind(page_entry.bind(str(item.id), siblings.map(func(other: Dictionary) -> String: return str(other.id)))))
	return tile


## صفحة العلامة: صورة كبيرة، ثم الاسم والمعنى وما تفعله، ثم أسئلة الدليل عنها بأجوبتها. السابق والتالي في مجموعتها.
func page_entry(entry_id: String, order: Array = []) -> void:
	var item := TheoryLessons.entry(entry_id)
	screen.set_title(ContentDB.localized(item.get("name", "")))
	var body := screen.row(30)
	body.name = "SignDetail"
	screen.add(body)
	var picture := theory.art(str(item.image), DETAIL_ART)
	picture.custom_minimum_size = Vector2(DETAIL_ART, DETAIL_ART)
	picture.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(picture)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 6)
	body.add_child(screen.wide(words))
	words.add_child(screen.text(ContentDB.localized(TheoryLessons.group(str(item.group)).get("name", "")), UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW))
	words.add_child(screen.label("SIGNBOOK_MEANING", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED, true))
	var meaning := screen.text(ContentDB.localized(item.get("meaning", "")), 30, UiTheme.LANE_WHITE)
	meaning.name = "SignMeaning"
	words.add_child(meaning)
	if ContentDB.localized(item.get("action", "")) != "":
		words.add_child(screen.label("SIGNBOOK_ACTION", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED, true))
		words.add_child(screen.text(ContentDB.localized(item.action), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
	if str(item.get("source", "")) == "game":
		words.add_child(screen.label("SIGNBOOK_GAME", UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW, true))
		words.add_child(screen.text(screen.tr("GUIDE_SIGN_UNVERIFIED"), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	for question_id: Variant in item.get("questions", []):
		var record := _record(str(question_id))
		if record.is_empty():
			continue
		var box := screen.card(UiTheme.SIGN_BLUE.darkened(0.5), 4)
		screen.add(box.get_parent())
		box.add_child(screen.label("SIGNBOOK_FROM_GUIDE", UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW, true))
		box.add_child(screen.text(str(record.q), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
		box.add_child(screen.text("✔ " + str((record.options as Array)[int(record.answer)]), UiTheme.SIZE_BODY, TheoryPages.GOOD))
	_neighbours(entry_id, order)


func _neighbours(entry_id: String, order: Array) -> void:
	var at := order.find(entry_id)
	if at < 0:
		return
	var previous := screen.button("ACADEMY_PREVIOUS", Vector2(220, AcademyScreen.TOUCH))
	previous.name = "SignPrevious"
	previous.disabled = at == 0
	if at > 0:
		previous.pressed.connect(screen.replace.bind(page_entry.bind(str(order[at - 1]), order)))
	screen.footer(previous)
	var count := screen.number("%d / %d" % [at + 1, order.size()], UiTheme.SIZE_VALUE, UiTheme.TEXT_MUTED)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	screen.footer(count)
	var next := screen.button("ACADEMY_NEXT", Vector2(220, AcademyScreen.TOUCH), UiTheme.PALM_GREEN)
	next.name = "SignNext"
	next.disabled = at == order.size() - 1
	if at < order.size() - 1:
		next.pressed.connect(screen.replace.bind(page_entry.bind(str(order[at + 1]), order)))
	screen.footer(next)


func _record(question_id: String) -> Dictionary:
	for record: Dictionary in TheoryCourse.records():
		if str(record.id) == question_id:
			return record
	return {}


func _texture(image: String) -> Texture2D:
	var path := "res://assets/" + image
	return load(path) if ResourceLoader.exists(path) else null
