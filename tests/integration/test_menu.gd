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


func test_credits_window_names_every_source_and_carries_the_licence_texts() -> void:
	_menu._about_dialog.visible = true
	var button := _menu.find_child("CreditsButton", true, false) as Button
	assert_not_null(button, "the about window opens the credits")
	button.pressed.emit()
	assert_true(_menu._credits_dialog.visible)
	var shown := PackedStringArray()
	for child in _menu._credits_list.get_children():
		shown.append((child as Label).text)
	var text := "\n".join(shown)
	for entry: Dictionary in ContentDB.get_doc("credits").entries:
		assert_true(text.contains(str(entry.author)), "%s is credited" % entry.id)
		assert_true(text.contains(str(entry.url).split(" ")[0]), "%s links its source" % entry.id)
	for needed in ["© OpenStreetMap contributors", "CC BY 4.0", "Permission is hereby granted", "SIL OPEN FONT LICENSE", "Juan Linietsky"]:
		assert_true(text.contains(needed), "credits carry '%s'" % needed)
	_back()
	assert_false(_menu._credits_dialog.visible, "back closes the credits first")
	assert_true(_menu._about_dialog.visible, "and leaves the about window under it")


func test_credits_window_fits_a_phone_screen() -> void:
	_menu.open_credits()
	await wait_frames(2)
	var panel := _menu._credits_dialog.get_child(0) as Control
	var screen := _menu.get_viewport_rect().size
	assert_lte(panel.size.y, screen.y, "the credits card fits the screen height")
