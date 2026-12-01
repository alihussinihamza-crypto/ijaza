extends CanvasLayer
## عدّاد الأداء لنسخ التجربة: يعرض الإطارات ونداءات الرسم والمضلعات وذاكرة الخامات
## مقابل ميزانية المشهد الحالي المحددة في data/perf_budget.json.
## يظهر في نسخ debug فقط، مطوياً إلى سطر الإطارات. اللمس عليه يفتحه ويطويه.

const UPDATE_INTERVAL := 0.5
const BYTES_PER_MB := 1048576.0
const SETTING_KEY := "debug/perf_hud"
## موضعه فوق القائمة: منتصف الحافة اليسرى. المنتصف فارغ في الاتجاهين العربي والإنجليزي،
## وأعلى الوسط كان يغطي زر الأكاديمية على هاتف صاحب المشروع.
const MENU_CORNER := Control.PRESET_CENTER_LEFT

## مفتاح القياس -> [مفتاح الترجمة، مفتاح الحد في الميزانية، هل الأعلى أفضل].
const METRICS := {
	"fps": ["PERF_FPS", "min_fps", true],
	"draw_calls": ["PERF_DRAW_CALLS", "max_draw_calls", false],
	"primitives": ["PERF_PRIMITIVES", "max_primitives", false],
	"texture_mem_mb": ["PERF_TEXTURE_MEM", "max_texture_mem_mb", false],
	"static_mem_mb": ["PERF_STATIC_MEM", "max_static_mem_mb", false],
}

var _budget: Dictionary = {}
var _labels: Dictionary = {}
var _accumulated := 0.0
## مطوي افتراضياً إلى سطر الإطارات حتى لا يغطي الواجهة. اللمس عليه يفتحه.
var _expanded := false
var _panel: PanelContainer


func _ready() -> void:
	layer = 100
	visible = OS.is_debug_build() or bool(SaveSystem.get_setting(SETTING_KEY, false))
	if not visible:
		set_process(false)
		return
	_build()
	set_scene_budget("boot")
	_refresh()


func _process(delta: float) -> void:
	_accumulated += delta
	if _accumulated >= UPDATE_INTERVAL:
		_accumulated = 0.0
		_refresh()


## يحدّد ميزانية المشهد التي تُقارَن بها القياسات.
func set_scene_budget(scene_id: String) -> void:
	var scenes: Variant = ContentDB.get_doc("perf_budget").get("scenes", {})
	_budget = scenes.get(scene_id, {}) if scenes is Dictionary else {}


## قياسات الإطار الحالي.
func sample() -> Dictionary:
	var viewport_rid := get_viewport().get_viewport_rid()
	var canvas_draw_calls := RenderingServer.viewport_get_render_info(
		viewport_rid,
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	# المجموع يشمل نداءات الواجهة ثنائية الأبعاد، فلا تُجمع معه مرة ثانية.
	var total_draw_calls := RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	return {
		"fps": Engine.get_frames_per_second(),
		"draw_calls": maxi(total_draw_calls, canvas_draw_calls),
		"primitives": RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"texture_mem_mb": RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / BYTES_PER_MB,
		"static_mem_mb": OS.get_static_memory_usage() / BYTES_PER_MB,
	}


## في مشاهد القيادة ينتقل العدّاد إلى أعلى اليسار مطوياً، حتى لا يغطي المرايا. اللمس عليه يفتحه.
func set_compact(compact: bool) -> void:
	if _panel == null:
		return
	_expanded = false
	if compact:
		_panel.layout_direction = Control.LAYOUT_DIRECTION_LTR
		_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 8)
		_panel.position.y += 70.0
	else:
		_panel.layout_direction = Control.LAYOUT_DIRECTION_INHERITED
		_panel.set_anchors_and_offsets_preset(MENU_CORNER, Control.PRESET_MODE_MINSIZE, 8)
	_refresh()
	_panel.reset_size()


## هل القيمة خارج حدّ الميزانية؟
static func is_over_budget(value: float, limit: Variant, higher_is_better: bool) -> bool:
	if limit == null:
		return false
	return value < float(limit) if higher_is_better else value > float(limit)


func _build() -> void:
	var panel := PanelContainer.new()
	_panel = panel
	# السمة لا تنتقل عبر CanvasLayer، فتُسنَد هنا صراحةً ليُستخدم خط اللعبة.
	panel.theme = get_tree().root.theme
	panel.set_anchors_and_offsets_preset(MENU_CORNER, Control.PRESET_MODE_MINSIZE, 8)
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.72)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	panel.gui_input.connect(_on_panel_input)
	add_child(panel)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", -10)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(grid)
	for metric: String in METRICS:
		var name_label := _small_label()
		name_label.text = METRICS[metric][0]
		grid.add_child(name_label)
		# الأرقام في عمود مستقل من اليسار إلى اليمين، حتى لا يختلط ترتيبها بالنص العربي.
		var value_label := _small_label()
		value_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		value_label.text_direction = Control.TEXT_DIRECTION_LTR
		grid.add_child(value_label)
		_labels[metric] = [name_label, value_label]


func _small_label() -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 16)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _refresh() -> void:
	var values := sample()
	for metric: String in METRICS:
		var spec: Array = METRICS[metric]
		var limit: Variant = _budget.get(spec[1])
		var value: float = values[metric]
		var text := str(roundi(value))
		if limit != null:
			text += " / %d" % int(limit)
		var over := is_over_budget(value, limit, spec[2])
		if over:
			# علامة نصية مع اللون، حتى لا يعتمد التنبيه على اللون وحده.
			text += " (!)"
		var color := UiTheme.WARNING_RED if over else UiTheme.LANE_WHITE
		for label: Label in _labels[metric]:
			label.visible = _expanded or metric == "fps"
			label.add_theme_color_override("font_color", color)
		_labels[metric][1].text = text


func _on_panel_input(event: InputEvent) -> void:
	# اللمس يصل هنا كنقرة فأرة محاكاة، فيكفي نوع واحد من الأحداث.
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_expanded = not _expanded
		_refresh()
		_panel.reset_size()
