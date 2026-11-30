class_name SignAtlas
extends Node
## لوحات المحلات: أسماؤها من data/street_signs.json، تُرسم كلها مرة واحدة في خامة واحدة عند بدء الخريطة،
## ثم تُعرض على مسطحات فوق المحلات بنداء رسم واحد. في الليل تضيء اللوحات من الداخل.

const CELL := Vector2i(340, 120)
const COLUMNS := 3
const ROWS := 8
const ASPECT := 340.0 / 120.0
## [خلفية، كتابة]
const PALETTE := [
	["0d4f8b", "ffffff"], ["b3261e", "fff3d6"], ["0f6b4a", "ffffff"], ["f2b705", "1a1a1a"],
	["ffffff", "b3261e"], ["1c1c22", "f2b705"], ["6a1b6f", "ffffff"], ["e8e2d0", "0d4f8b"],
]

var material := StandardMaterial3D.new()
var count := 0

var _viewport: SubViewport
var _tool := SurfaceTool.new()
var _empty := true


func _init() -> void:
	name = "SignAtlas"
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	material.roughness = 0.6
	material.emission_enabled = true
	material.emission_energy_multiplier = 0.0
	count = mini((ContentDB.get_doc("street_signs").get("shops", []) as Array).size(), COLUMNS * ROWS)


func _ready() -> void:
	var names: Array = ContentDB.get_doc("street_signs").get("shops", [])
	# بلا شاشة (الاختبارات) لا يُرسم شيء: اللوحات تبقى بلون واحد.
	if count == 0 or DisplayServer.get_name() == "headless":
		return
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(CELL.x * COLUMNS, CELL.y * ROWS)
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)
	# اتجاه ثابت: الواجهة العربية تعكس مواضع العناصر، واللوحات لها خانات محددة في الخامة.
	var sheet := Control.new()
	sheet.layout_direction = Control.LAYOUT_DIRECTION_LTR
	sheet.size = Vector2(_viewport.size)
	_viewport.add_child(sheet)
	for index in count:
		var colors: Array = PALETTE[index % PALETTE.size()]
		var origin := Vector2((index % COLUMNS) * CELL.x, (index / COLUMNS) * CELL.y)
		var back := ColorRect.new()
		back.layout_direction = Control.LAYOUT_DIRECTION_LTR
		back.color = Color(str(colors[0]))
		back.position = origin
		back.size = Vector2(CELL)
		sheet.add_child(back)
		var rim := ReferenceRect.new()
		rim.layout_direction = Control.LAYOUT_DIRECTION_LTR
		rim.border_color = Color(str(colors[1]), 0.85)
		rim.border_width = 3.0
		rim.editor_only = false
		rim.position = origin + Vector2(7, 7)
		rim.size = Vector2(CELL) - Vector2(14, 14)
		sheet.add_child(rim)
		var label := Label.new()
		label.layout_direction = Control.LAYOUT_DIRECTION_LTR
		label.text = ContentDB.localized(names[index])
		label.add_theme_font_override("font", UiTheme.font_bold)
		label.add_theme_font_size_override("font_size", 42)
		label.add_theme_color_override("font_color", Color(str(colors[1])))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.clip_text = true
		label.position = origin + Vector2(12, 0)
		label.size = Vector2(CELL) - Vector2(24, 0)
		sheet.add_child(label)
	_bake.call_deferred()


## ينسخ ما رُسم إلى خامة ثابتة بمستويات تصغير، ثم يستغني عن نافذة الرسم.
func _bake() -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	if not is_instance_valid(_viewport):
		return
	var image := _viewport.get_texture().get_image()
	if image != null and not image.is_empty():
		image.generate_mipmaps()
		var texture := ImageTexture.create_from_image(image)
		material.albedo_texture = texture
		material.emission_texture = texture
	_viewport.queue_free()


## مقدار الليل يضيء اللوحات.
func set_night(night: float) -> void:
	material.emission_energy_multiplier = night * 1.6


## لوحة على مسطح. pose: مركزها، و +Z المحلي نحو الناظر.
func add_sign(pose: Transform3D, size: Vector2, index: int) -> void:
	if count == 0:
		return
	_empty = false
	index = index % count
	var u0 := float(index % COLUMNS) / COLUMNS
	var v0 := float(index / COLUMNS) / ROWS
	var u1 := u0 + 1.0 / COLUMNS
	var v1 := v0 + 1.0 / ROWS
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var corners := [
		[Vector3(-hx, hy, 0), Vector2(u0, v0)], [Vector3(hx, hy, 0), Vector2(u1, v0)],
		[Vector3(hx, -hy, 0), Vector2(u1, v1)], [Vector3(-hx, -hy, 0), Vector2(u0, v1)],
	]
	for corner: int in [0, 1, 2, 0, 2, 3]:
		_tool.set_normal(pose.basis.z)
		_tool.set_uv(corners[corner][1])
		_tool.add_vertex(pose * (corners[corner][0] as Vector3))


func build_instance() -> MeshInstance3D:
	if _empty:
		return null
	var instance := MeshInstance3D.new()
	instance.name = "Signs"
	instance.mesh = _tool.commit()
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance
