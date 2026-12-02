extends SceneTree
## لقطات صفحة المتجر من داخل اللعبة (Google Play: نسبة لا تتجاوز 2:1، فتُلتقط 1920x1080).
## تُكتب في build/store/ (خارج المستودع: بعضها يُظهر مجسّم رجل المرور الخاص بصاحب المشروع).
##
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --resolution 1920x1080 \
##       --position 0,0 -s tools/store_shots.gd
##   xvfb-run -a -s "-screen 0 1024x500x24" godot --rendering-driver opengl3 --resolution 1024x500 \
##       --position 0,0 -s tools/store_shots.gd -- feature
##
## يُشغَّل بـ -s فلا يذكر أصناف المشروع بأسمائها (CLAUDE.md): وصول ديناميكي فقط.

const OUT := "res://build/store/"

var _save: Node
var _restore := {}


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _shot(file: String) -> void:
	# عدّاد الإطارات أداة قياس لا جزء من اللعبة المعروضة (يُظهره _ready في نسخة debug، فيُخفى عند كل لقطة).
	(root.get_node("PerfHud") as CanvasLayer).visible = false
	await process_frame
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(OUT + file)
	root.get_texture().get_image().save_png(path)
	print("store shot ", path)


func _setting(key: String, value: Variant) -> void:
	if not _restore.has(key):
		_restore[key] = _save.call("get_setting", key, null)
	_save.call("set_setting", key, value)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_save = root.get_node("SaveSystem")
	load("res://scripts/rules/driver_record.gd").set("save_path", "user://store_driver_record.json")
	load("res://scripts/academy/academy_progress.gd").set("save_path", "user://store_academy.json")
	_setting("graphics/auto_quality", false)
	TranslationServer.set_locale("ar")
	if "feature" in OS.get_cmdline_user_args():
		await _feature()
	else:
		await _screens()
	for key: String in _restore:
		_save.call("set_setting", key, _restore[key])
	quit()


func _screens() -> void:
	_setting("graphics/time_of_day", "sunset")
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await _frames(240)
	await _shot("01_menu.png")
	var menu: Node = current_scene
	var academy: Node = menu.get("_academy")
	var theory: Object = academy.get("theory")
	var chapter := str((root.get_node("ContentDB").get_doc("theory_guide").get("chapters", [{}]) as Array)[1].get("id", ""))
	academy.call("open_page", Callable(theory.get("lessons"), "page_lesson").bind(chapter, 0, 1))
	await _frames(60)
	await _shot("05_lesson.png")
	academy.call("open_page", Callable(theory.get("signs"), "page_group").bind("warning"))
	await _frames(30)
	await _shot("06_signs.png")
	academy.visible = false

	await _drive("najaf", "sunset", "02_najaf.png")
	await _drive("najaf", "noon", "")
	var session: Node = current_scene
	session.get("hud").visible = false
	var eye := Camera3D.new()
	eye.fov = 50.0
	eye.far = 3000.0
	# كاميرا جديدة ترى طبقات المشهد وحدها، وإلا أضاءتها شمس المرايا أيضاً (CLAUDE.md).
	eye.cull_mask = int((load("res://scripts/world/atmosphere.gd") as Script).get_script_constant_map()["SCENE_CAMERA_MASK"])
	session.add_child(eye)
	eye.make_current()
	# الحرم من فوق أسطح المدينة القديمة: المعلم الأول في الخريطة.
	var network: Object = session.get("yard").get("network")
	var cells: Array = root.get_node("ContentDB").get_doc("najaf").landmark.cells
	var middle := Vector2i((int(cells[0][0]) + int(cells[1][0])) / 2, (int(cells[0][1]) + int(cells[1][1])) / 2)
	var centre: Vector2 = network.call("cell_center", middle)
	eye.global_transform = Transform3D(Basis(), Vector3(centre.x + 41.0, 40.0, centre.y + 113.0)).looking_at(Vector3(centre.x, 33.0, centre.y), Vector3.UP)
	await _frames(5)
	await _shot("03_shrine.png")
	await _drive("downtown", "night", "04_night.png")
	await _drive("training_yard", "noon", "07_yard.png")


func _drive(map: String, time: String, file: String) -> void:
	_setting("game/map", map)
	_setting("graphics/time_of_day", time)
	change_scene_to_file("res://scenes/world/driving_session.tscn")
	await _frames(240)
	var law: Variant = current_scene.get("law")
	if law != null:
		law.set("_phone_timer", 9999.0)
	if not file.is_empty():
		await _shot(file)


## صورة العرض 1024x500: لقطة الحرم خلف الأيقونة واسم اللعبة.
func _feature() -> void:
	var image := Image.load_from_file(ProjectSettings.globalize_path(OUT + "03_shrine.png"))
	if image == null or image.is_empty():
		push_error("run the screens first: build/store/03_shrine.png is missing")
		return
	var canvas := Control.new()
	# اللوحة يمين الصورة واسم اللعبة بالعربية، أياً كان اتجاه الواجهة.
	canvas.layout_direction = Control.LAYOUT_DIRECTION_LTR
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(canvas)
	var back := TextureRect.new()
	back.texture = ImageTexture.create_from_image(image)
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(back)
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.08, 0.22, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	shade.offset_left = -560.0
	canvas.add_child(shade)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	box.offset_left = -540.0
	box.offset_right = -40.0
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	canvas.add_child(box)
	var icon := TextureRect.new()
	icon.texture = load("res://assets/ui/icon.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(150, 150)
	box.add_child(icon)
	var font: Font = load("res://assets/fonts/Cairo-Variable.ttf")
	var bold := FontVariation.new()
	bold.base_font = font
	bold.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800}
	for line: Array in [["APP_TITLE", 92, Color("ffc928")], ["APP_SUBTITLE", 40, Color.WHITE]]:
		var label := Label.new()
		label.text = TranslationServer.translate(line[0])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", bold)
		label.add_theme_font_size_override("font_size", line[1])
		label.add_theme_color_override("font_color", line[2])
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
		label.add_theme_constant_override("shadow_offset_y", 3)
		box.add_child(label)
	await _frames(10)
	await _shot("feature_graphic.png")
