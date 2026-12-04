extends GutTest
## القائمة الرئيسية: زر الرجوع يسأل قبل الخروج، و«حول اللعبة» نافذة لا تزيح التنبيهات.

var _menu: Control


func before_each() -> void:
	_menu = (load("res://scenes/ui/boot_screen.tscn") as PackedScene).instantiate()
	add_child_autofree(_menu)
	await get_tree().process_frame


func _back() -> void:
	_menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)


func test_back_on_the_menu_asks_before_leaving() -> void:
	assert_false(_menu.exit_dialog_open())
	_back()
	assert_true(_menu.exit_dialog_open(), "the game must still be running, with the question on screen")
	assert_true(is_instance_valid(_menu) and _menu.is_inside_tree())


func test_back_again_or_stay_closes_the_question() -> void:
	_back()
	_back()
	assert_false(_menu.exit_dialog_open(), "second back means: I did not mean it")
	_back()
	(_menu.find_child("Stay", true, false) as Button).pressed.emit()
	assert_false(_menu.exit_dialog_open())


func test_back_closes_what_is_open_before_asking_to_leave() -> void:
	_menu._about_dialog.visible = true
	_back()
	assert_false(_menu._about_dialog.visible)
	assert_false(_menu.exit_dialog_open())
	_menu._academy.open()
	_back()
	assert_false(_menu._academy.visible)
	assert_false(_menu.exit_dialog_open())


func test_loading_cover_never_stays_over_the_menu() -> void:
	# بلا شاشة لا مشهد يُبنى: الغطاء لا يظهر، والقائمة تعمل.
	assert_false(_menu.loading())
	_menu._show_loading()
	assert_true(_menu.loading())
	_back()
	assert_false(_menu.exit_dialog_open(), "back does nothing while the game is loading")


func test_splash_carries_the_brand_not_a_black_screen() -> void:
	assert_true(bool(ProjectSettings.get_setting("application/boot_splash/show_image")))
	assert_true(ResourceLoader.exists(str(ProjectSettings.get_setting("application/boot_splash/image"))))
	var background: Color = ProjectSettings.get_setting("application/boot_splash/bg_color")
	assert_almost_eq(background.r, UiTheme.BRAND_NAVY.r, 0.01)
	assert_almost_eq(background.g, UiTheme.BRAND_NAVY.g, 0.01)
	assert_almost_eq(background.b, UiTheme.BRAND_NAVY.b, 0.01)


func test_exit_question_is_translated() -> void:
	for key: String in ["EXIT_QUESTION", "EXIT_YES", "EXIT_NO", "QUALITY_LOWERED", "SETTING_AUTO_QUALITY", "LOADING"]:
		assert_ne(tr(key), key)


func test_about_window_fits_a_phone_screen() -> void:
	_menu._about_dialog.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	var panel := _menu._about_dialog.get_child(0) as Control
	# لوحة التصميم 1280x720، والهاتف أعرض لا أطول.
	assert_lt(panel.size.y, 620.0)
	assert_lt(panel.size.x, 1100.0)


func test_sound_window_cycles_music_and_effects_and_back_closes_it() -> void:
	var saved_music: Variant = GameSettings.value(AudioMix.MUSIC_SETTING)
	var saved_effects: Variant = GameSettings.value(AudioMix.EFFECTS_SETTING)
	GameSettings.set_value(AudioMix.MUSIC_SETTING, 1.0)
	GameSettings.set_value(AudioMix.EFFECTS_SETTING, 1.0)
	(_menu.find_child("Sound", true, false) as Button).pressed.emit()
	assert_true(_menu.sound_dialog_open())
	var music := _menu._sound_buttons[AudioMix.MUSIC_SETTING] as Button
	assert_eq(music.text, "100%")
	music.pressed.emit()
	assert_eq(GameSettings.value(AudioMix.MUSIC_SETTING), 0.5)
	assert_eq(music.text, "50%")
	(_menu._sound_buttons[AudioMix.EFFECTS_SETTING] as Button).pressed.emit()
	assert_eq(GameSettings.value(AudioMix.EFFECTS_SETTING), 0.5)
	_back()
	assert_false(_menu.sound_dialog_open())
	assert_false(_menu.exit_dialog_open(), "back closes the window first")
	GameSettings.set_value(AudioMix.MUSIC_SETTING, saved_music)
	GameSettings.set_value(AudioMix.EFFECTS_SETTING, saved_effects)


## نص كل Label في النافذة، في الأقسام المفتوحة أيضاً.
func _credits_text() -> String:
	var shown := PackedStringArray()
	for label in _menu._credits_list.find_children("*", "Label", true, false):
		if (label as Label).is_visible_in_tree():
			shown.append((label as Label).text)
	return "\n".join(shown)


func _credits_headers() -> Array:
	return _menu._credits_list.get_children().filter(func(child: Node) -> bool: return child.has_meta(&"credits_section"))


func test_credits_window_names_every_source_and_carries_the_licence_texts() -> void:
	_menu._about_dialog.visible = true
	var button := _menu.find_child("CreditsButton", true, false) as Button
	assert_not_null(button, "the about window opens the credits")
	button.pressed.emit()
	assert_true(_menu._credits_dialog.visible)
	var text := _credits_text()
	for entry: Dictionary in ContentDB.get_doc("credits").entries:
		assert_true(text.contains(str(entry.author)), "%s is credited" % entry.id)
		assert_true(text.contains(str(entry.url).split(" ")[0]), "%s links its source" % entry.id)
	# النصوص الطويلة مطوية ولم تُبنَ بعد (القرار 255): ما يُبنى عند الفتح قصير.
	assert_lt(text.length(), 12000, "only the attributions are built at first open")
	assert_false(text.contains("Permission is hereby granted"), "licence texts wait for their heading")
	var headers := _credits_headers()
	assert_gt(headers.size(), 5, "the engine, the full licence texts and the engine's licences are sections")
	for header: Button in headers:
		header.pressed.emit()
	text = _credits_text()
	for needed in ["CC BY 4.0", "Permission is hereby granted", "SIL OPEN FONT LICENSE", "Juan Linietsky"]:
		assert_true(text.contains(needed), "credits carry '%s'" % needed)
	(headers[0] as Button).pressed.emit()
	assert_false(_credits_text().contains("Juan Linietsky"), "a second tap folds the section")
	_back()
	assert_false(_menu._credits_dialog.visible, "back closes the credits first")
	assert_true(_menu._about_dialog.visible, "and leaves the about window under it")


## النافذة كانت تبقى بلغة أول فتح (القرار 257).
func test_credits_follow_the_language() -> void:
	var start := Localization.current()
	Localization.apply_locale("ar", false)
	var first: Dictionary = ContentDB.get_doc("credits").entries[0].title
	_menu.open_credits()
	assert_true(_credits_text().contains(str(first.ar)))
	_back()
	_menu._on_language_pressed()
	assert_eq(Localization.current(), "en")
	_menu.open_credits()
	var text := _credits_text()
	assert_true(text.contains(str(first.en)), "rebuilt in English")
	assert_false(text.contains(str(first.ar)))
	assert_true((_credits_headers()[0] as Button).text.contains(tr("CREDITS_ENGINE")), "the engine heading too")
	_back()
	Localization.apply_locale(start)


## المشهد الحي خلف القائمة يتوقف ما دامت النافذة مفتوحة، ويعود حين تُغلق (القرار 255).
func test_the_live_scene_pauses_behind_the_credits() -> void:
	var backdrop := MenuBackdrop.new()
	add_child_autofree(backdrop)
	await get_tree().process_frame
	_menu._backdrop = backdrop
	_menu._about_dialog.visible = true
	(_menu.find_child("CreditsButton", true, false) as Button).pressed.emit()
	assert_false(backdrop.visible, "not drawn behind the credits")
	assert_true(get_viewport().disable_3d)
	_back()
	assert_true(backdrop.visible, "live again once they close")
	assert_false(get_viewport().disable_3d)
	_menu.open_credits()
	# لمس الستار خارج البطاقة يغلقها أيضاً.
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	_menu._credits_dialog.gui_input.emit(click)
	assert_false(_menu._credits_dialog.visible)
	assert_true(backdrop.visible)
	_menu._backdrop = null


## «نسخة تجريبية — المرحلة 8» لا تظهر في نسخة المتجر (القرار 257).
func test_the_test_build_line_shows_only_in_debug_builds() -> void:
	assert_true((_menu.find_child("BuildPhase", true, false) as Label).visible, "the tests run a debug build")
	var release := (load("res://scenes/ui/boot_screen.tscn") as PackedScene).instantiate()
	release.debug_build = false
	add_child_autofree(release)
	await get_tree().process_frame
	assert_false((release.find_child("BuildPhase", true, false) as Label).visible)


func test_credits_window_fits_a_phone_screen() -> void:
	_menu.open_credits()
	await wait_frames(2)
	var panel := _menu._credits_dialog.get_child(0) as Control
	var screen := _menu.get_viewport_rect().size
	assert_lte(panel.size.y, screen.y, "the credits card fits the screen height")


func test_every_menu_button_fits_the_screen() -> void:
	await get_tree().process_frame
	var screen := _menu.get_viewport_rect()
	for button: Button in _menu.find_children("*", "Button", true, false):
		if not button.is_visible_in_tree():
			continue
		assert_true(screen.encloses(button.get_global_rect()), "%s is on screen" % button.text)


func test_the_two_city_buttons_read_apart_and_the_build_line_names_this_phase() -> void:
	# «المدينة» بجانب «مركز المدينة» كانا يلتبسان (مراجعة المرحلة 8).
	for locale: String in ["ar", "en"]:
		Localization.apply_locale(locale, false)
		var city := tr("MENU_START_CITY")
		var centre := tr("MENU_START_DOWNTOWN")
		assert_false(centre.contains(city) or city.contains(centre), "%s: «%s» and «%s» read apart" % [locale, city, centre])
		assert_true(tr("BUILD_PHASE").contains("8"), locale + ": the test build line names Phase 8")
	Localization.apply_locale("ar", false)
