extends Node
## هوية الواجهة: ألوان من الشارع العراقي وخط Cairo.
## التباين عالٍ ليُقرأ تحت الشمس، والأزرار كبيرة للمس.

const TAXI_YELLOW := Color("f2b705")
const SIGN_BLUE := Color("1f5fa8")
const SIGN_BLUE_LIGHT := Color("2f78cc")
const SIGN_BLUE_DARK := Color("174a85")
const ASPHALT_DARK := Color("1e2125")
## كحلي الأيقونة التي زوّدها صاحب المشروع: خلفية شاشة الإقلاع وشاشة التحميل (project.godot يحمل اللون نفسه).
const BRAND_NAVY := Color("002259")
const ASPHALT := Color("2d3138")
const ASPHALT_LIGHT := Color("454b55")
const PALM_GREEN := Color("2e7d4f")
const LANE_WHITE := Color("f5f5f2")
const TEXT_MUTED := Color("b8bec9")
const WARNING_RED := Color("e0483d")

const FONT_PATH := "res://assets/fonts/Cairo-Variable.ttf"
const WEIGHT_REGULAR := 500
const WEIGHT_BOLD := 800

const SIZE_SMALL := 20
const SIZE_BODY := 24
const SIZE_VALUE := 26
const SIZE_HEADING := 32
const SIZE_SUBTITLE := 34
const SIZE_TITLE := 92

## أصغر بُعد لهدف اللمس، بوحدات اللوحة (1280x720).
const TOUCH_MIN := 88
const SCREEN_PADDING := 32

var font_regular: Font
var font_bold: Font


func _ready() -> void:
	font_regular = _make_font(WEIGHT_REGULAR)
	font_bold = _make_font(WEIGHT_BOLD)
	get_tree().root.theme = _build_theme()


func card_style(accent: Color = SIGN_BLUE) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = ASPHALT
	style.set_corner_radius_all(16)
	style.set_content_margin_all(24)
	style.content_margin_top = 16
	# شريط علوي بدل الجانبي حتى لا يتأثر باتجاه اللغة.
	style.border_width_top = 6
	style.border_color = accent
	return style


func _make_font(weight: int) -> FontVariation:
	var variation := FontVariation.new()
	variation.base_font = load(FONT_PATH)
	var tag := TextServerManager.get_primary_interface().name_to_tag("wght")
	variation.variation_opentype = {tag: weight}
	return variation


func _build_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = font_regular
	theme.default_font_size = SIZE_BODY

	theme.set_color("font_color", "Label", LANE_WHITE)

	theme.set_font("font", "Button", font_bold)
	theme.set_font_size("font_size", "Button", SIZE_VALUE)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		theme.set_color(color_name, "Button", LANE_WHITE)
	theme.set_stylebox("normal", "Button", _button_style(SIGN_BLUE))
	theme.set_stylebox("hover", "Button", _button_style(SIGN_BLUE_LIGHT))
	theme.set_stylebox("pressed", "Button", _button_style(SIGN_BLUE_DARK))
	theme.set_stylebox("focus", "Button", _focus_style())

	theme.set_stylebox("panel", "PanelContainer", card_style())
	return theme


func _button_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(14)
	style.set_content_margin_all(16)
	style.content_margin_left = 28
	style.content_margin_right = 28
	return style


func _focus_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.set_corner_radius_all(14)
	style.set_border_width_all(4)
	style.border_color = TAXI_YELLOW
	return style
