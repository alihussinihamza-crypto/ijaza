extends Node
## هوية الواجهة (القرار 373): كحلي الأيقونة أساساً، وذهبي دافئ للتمييز، وخط Cairo.
## البطاقات مستديرة بظل ناعم، والأزرار «نغمية»: سطح كحلي يميل إلى لون الزر وحافة ملونة وحافة سفلية أعمق
## تعطيه ملمس زر يُضغط. الألوان كلها هنا: أسماء الثوابت القديمة باقية وقيمها من اللوحة الجديدة.
## التباين عالٍ ليُقرأ تحت الشمس، والأزرار كبيرة للمس.

# --- اللوحة ------------------------------------------------------------------
## كحلي الأيقونة التي زوّدها صاحب المشروع: خلفية شاشة الإقلاع وشاشة التحميل (project.godot يحمل اللون نفسه).
const BRAND_NAVY := Color("002259")
## درجات الكحلي من الخلفية إلى السطح المرتفع.
const NAVY_950 := Color("050d22")
const NAVY_900 := Color("0b1838")
const NAVY_850 := Color("102150")
const NAVY_800 := Color("172b5f")
const NAVY_700 := Color("223a78")
## خط رفيع على حواف البطاقات.
const HAIRLINE := Color(1, 1, 1, 0.09)
const SHADOW := Color(0, 0.01, 0.06, 0.45)

const TAXI_YELLOW := Color("ffc233")
const GOLD_DEEP := Color("e8a317")
const SIGN_BLUE := Color("2f6fea")
const SIGN_BLUE_LIGHT := Color("4c86f2")
const SIGN_BLUE_DARK := Color("2459c4")
const PALM_GREEN := Color("1ea672")
const WARNING_RED := Color("ef4f4a")
## أسماء قديمة لدرجات الكحلي: خلفية الشاشات، والبطاقة، والسطح المرتفع.
const ASPHALT_DARK := NAVY_950
const ASPHALT := NAVY_900
const ASPHALT_LIGHT := NAVY_700
const LANE_WHITE := Color("f4f6fb")
const TEXT_MUTED := Color("a9b5d3")

const FONT_PATH := "res://assets/fonts/Cairo-Variable.ttf"
const WEIGHT_REGULAR := 500
const WEIGHT_SEMIBOLD := 700
const WEIGHT_BOLD := 800

const SIZE_SMALL := 20
const SIZE_BODY := 24
const SIZE_VALUE := 26
const SIZE_HEADING := 32
const SIZE_SUBTITLE := 30
const SIZE_TITLE := 80

## أصغر بُعد لهدف اللمس، بوحدات اللوحة (1280x720).
const TOUCH_MIN := 88
const SCREEN_PADDING := 32
const RADIUS_CARD := 20
const RADIUS_BUTTON := 16
## مدة الظهور التدريجي للصفحات والنوافذ (ثوانٍ).
const FADE_S := 0.16

const ICON_DIR := "res://assets/ui/icons/"

var font_regular: Font
var font_semibold: Font
var font_bold: Font


func _ready() -> void:
	font_regular = _make_font(WEIGHT_REGULAR)
	font_semibold = _make_font(WEIGHT_SEMIBOLD)
	font_bold = _make_font(WEIGHT_BOLD)
	get_tree().root.theme = _build_theme()


## أيقونة من assets/ui/icons (tools/make_ui_icons.py)، أو null إن غابت.
func icon(icon_name: String) -> Texture2D:
	var path := ICON_DIR + icon_name + ".svg"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## بطاقة: سطح كحلي بحافة رفيعة وظل ناعم. accent يرسم شريطاً علوياً رفيعاً (لا جانبياً: لا يتأثر باتجاه اللغة).
func card_style(accent: Color = SIGN_BLUE) -> StyleBoxFlat:
	var style := surface_style(NAVY_900, RADIUS_CARD)
	style.set_content_margin_all(24)
	style.content_margin_top = 18
	style.border_width_top = 4
	style.border_color = accent
	return style


## سطح بلا حافة ملونة: بطاقات المحتوى واللوحات.
func surface_style(color: Color = NAVY_900, radius: int = RADIUS_CARD) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(18)
	style.set_border_width_all(1)
	style.border_color = HAIRLINE
	style.shadow_color = SHADOW
	style.shadow_size = 14
	style.shadow_offset = Vector2(0, 5)
	style.anti_aliasing = true
	return style


## الكحليات (خلفية، بطاقة) والرماديات سطوح لا ألوان.
func is_surface(tint: Color) -> bool:
	var navy := tint.h > 0.55 and tint.h < 0.72 and tint.v < 0.55
	return navy or tint.s <= 0.3 or tint.v <= 0.2


## زر بلون: نغمي (سطح يميل إلى اللون بحافة منه) للألوان الزاهية، وسطح مرتفع للداكنة.
## state: normal أو hover أو pressed أو disabled.
func button_style(tint: Color, state: String = "normal") -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(RADIUS_BUTTON)
	style.set_content_margin_all(14)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.anti_aliasing = true
	var vivid := not is_surface(tint)
	if vivid:
		# الألوان المعتَّمة في الكود (darkened) تُعاد إلى درجتها الصافية: اللون يأتي من الخلط مع الكحلي.
		tint = Color.from_hsv(tint.h, minf(tint.s, 0.9), maxf(tint.v, 0.82))
	var mix := {"normal": 0.26, "hover": 0.34, "pressed": 0.42, "disabled": 0.08}.get(state, 0.26) as float
	# الألوان الدافئة (ذهبي، أحمر) تتعكّر رمادياً إن خُلطت بالكحلي: سطحها كحلي يكاد يكون صافياً وحافتها ملونة.
	var warm := tint.h < 0.2 or tint.h > 0.9
	if warm:
		mix *= 0.35
	style.bg_color = NAVY_850.lerp(tint, mix) if vivid else NAVY_800.lerp(Color.WHITE, mix * 0.18)
	style.set_border_width_all(2 if vivid else 1)
	style.border_color = Color(tint, 0.85) if vivid else Color(1, 1, 1, 0.13)
	# حافة سفلية أعمق: الزر يبدو مرفوعاً، ويهبط حين يُضغط.
	style.border_width_bottom = 2 if state == "pressed" else 5
	if vivid:
		style.border_color = Color(tint, 0.9)
	if state == "disabled":
		style.border_color = Color(1, 1, 1, 0.06)
		style.bg_color = NAVY_900
	if state != "pressed":
		style.shadow_color = Color(SHADOW, 0.35)
		style.shadow_size = 8
		style.shadow_offset = Vector2(0, 3)
	return style


## زر رئيسي ممتلئ (الفعل الأهم في الشاشة): ذهبي بنص كحلي.
func primary_style(state: String = "normal") -> StyleBoxFlat:
	var style := button_style(TAXI_YELLOW, state)
	var fill := {"normal": TAXI_YELLOW, "hover": TAXI_YELLOW.lightened(0.12), "pressed": GOLD_DEEP}.get(state, TAXI_YELLOW) as Color
	style.bg_color = fill
	style.border_color = GOLD_DEEP.darkened(0.25)
	style.border_width_left = 0
	style.border_width_right = 0
	style.border_width_top = 0
	return style


## يكسو زراً بالأسلوب النغمي بلون معيّن، بحالاته كلها.
func tint_button(button: Button, tint: Color) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, button_style(tint, state))
	button.add_theme_stylebox_override("focus", _focus_style())


## زر رئيسي ذهبي بنص كحلي.
func primary_button(button: Button) -> void:
	for state: String in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, primary_style(state))
	button.add_theme_stylebox_override("disabled", button_style(NAVY_800, "disabled"))
	button.add_theme_stylebox_override("focus", _focus_style())
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "icon_normal_color",
			"icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		button.add_theme_color_override(color_name, NAVY_950)


## أيقونة على زر بحجم ثابت.
func set_button_icon(button: Button, icon_name: String, size: int = 34) -> void:
	button.icon = icon(icon_name)
	button.add_theme_constant_override("icon_max_width", size)
	button.add_theme_constant_override("h_separation", 12)


## ظهور تدريجي قصير لعنصر يُفتح (صفحة، نافذة).
func fade_in(control: CanvasItem) -> void:
	if control == null or not control.is_inside_tree():
		return
	control.modulate.a = 0.0
	var tween := control.create_tween()
	tween.tween_property(control, "modulate:a", 1.0, FADE_S).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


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

	theme.set_font("font", "Button", font_semibold)
	theme.set_font_size("font_size", "Button", SIZE_VALUE)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		theme.set_color(color_name, "Button", LANE_WHITE)
	theme.set_color("font_disabled_color", "Button", Color(TEXT_MUTED, 0.6))
	for color_name: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		theme.set_color(color_name, "Button", LANE_WHITE)
	theme.set_constant("icon_max_width", "Button", 34)
	theme.set_constant("h_separation", "Button", 12)
	theme.set_stylebox("normal", "Button", button_style(NAVY_800))
	theme.set_stylebox("hover", "Button", button_style(NAVY_800, "hover"))
	theme.set_stylebox("pressed", "Button", button_style(NAVY_800, "pressed"))
	theme.set_stylebox("disabled", "Button", button_style(NAVY_800, "disabled"))
	theme.set_stylebox("focus", "Button", _focus_style())

	theme.set_stylebox("panel", "PanelContainer", card_style())
	theme.set_stylebox("panel", "Panel", surface_style())

	# أشرطة التمرير رفيعة ومستديرة.
	for bar: String in ["VScrollBar", "HScrollBar"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Color(1, 1, 1, 0.04)
		track.set_corner_radius_all(6)
		track.set_content_margin_all(3)
		theme.set_stylebox("scroll", bar, track)
		for state: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
			var grab := StyleBoxFlat.new()
			grab.bg_color = Color(1, 1, 1, {"grabber": 0.22, "grabber_highlight": 0.32, "grabber_pressed": 0.45}[state])
			grab.set_corner_radius_all(6)
			grab.set_content_margin_all(4)
			theme.set_stylebox(state, bar, grab)
	return theme


func _focus_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.set_corner_radius_all(RADIUS_BUTTON + 2)
	style.set_border_width_all(3)
	style.border_color = TAXI_YELLOW
	style.set_expand_margin_all(3)
	return style
