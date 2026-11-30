extends GutTest
## العربية أساسية، وكل نص في ملفات الترجمة لا في الكود.

const UI_CSV := "res://data/i18n/ui.csv"

var _original_locale: String


func before_each() -> void:
	_original_locale = TranslationServer.get_locale()


func after_each() -> void:
	TranslationServer.set_locale(_original_locale)


func test_default_and_fallback_locale_are_arabic() -> void:
	assert_eq(Localization.DEFAULT_LOCALE, "ar")
	assert_eq(ProjectSettings.get_setting("internationalization/locale/fallback"), "ar")


func test_app_starts_in_arabic() -> void:
	assert_eq(Localization.current(), "ar")


func test_arabic_is_right_to_left_and_english_is_not() -> void:
	Localization.apply_locale("ar", false)
	assert_true(Localization.is_rtl(), "Arabic must lay out right to left")
	Localization.apply_locale("en", false)
	assert_false(Localization.is_rtl(), "English must lay out left to right")


func test_translation_lookup_follows_locale() -> void:
	Localization.apply_locale("ar", false)
	assert_eq(tr("APP_TITLE"), "إجازة")
	Localization.apply_locale("en", false)
	assert_eq(tr("APP_TITLE"), "Ijaza")


func test_unsupported_locale_falls_back_to_arabic() -> void:
	Localization.apply_locale("xx", false)
	assert_eq(Localization.current(), "ar")


func test_next_locale_cycles_through_supported_locales() -> void:
	Localization.apply_locale("ar", false)
	assert_eq(Localization.next_locale(), "en")
	Localization.apply_locale("en", false)
	assert_eq(Localization.next_locale(), "ar")


func test_every_ui_key_has_text_in_every_language() -> void:
	var file := FileAccess.open(UI_CSV, FileAccess.READ)
	assert_not_null(file, "ui.csv must exist")
	if file == null:
		return
	var header := file.get_csv_line()
	assert_eq(Array(header), ["keys", "ar", "en"])
	var seen := {}
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() == 1 and row[0].is_empty():
			continue
		assert_eq(row.size(), header.size(), "column count for key %s" % row[0])
		assert_false(seen.has(row[0]), "duplicate key %s" % row[0])
		seen[row[0]] = true
		for column in range(1, row.size()):
			assert_false(row[column].strip_edges().is_empty(),
				"%s has no %s text" % [row[0], header[column]])
	assert_gt(seen.size(), 0, "ui.csv has keys")


func test_scripts_contain_no_arabic_display_text() -> void:
	var offenders := _find_arabic_in_code("res://scripts")
	assert_eq(offenders, [], "Arabic text belongs in data/, not in code")


func _find_arabic_in_code(dir_path: String) -> Array:
	var offenders: Array = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return offenders
	for sub in dir.get_directories():
		offenders.append_array(_find_arabic_in_code(dir_path.path_join(sub)))
	var arabic := RegEx.create_from_string("[\\x{0600}-\\x{06FF}]")
	for file_name in dir.get_files():
		if not file_name.ends_with(".gd"):
			continue
		var path := dir_path.path_join(file_name)
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			# التعليقات العربية مسموحة، والممنوع هو النص داخل الكود نفسه.
			var code := lines[i].get_slice("#", 0)
			if arabic.search(code) != null:
				offenders.append("%s:%d" % [path, i + 1])
	return offenders
