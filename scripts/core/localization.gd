extends Node
## لغة الواجهة واتجاهها. العربية هي الأساس والإنجليزية ثانوية.
## النصوص كلها في data/i18n/ui.csv، والكود يحمل المفاتيح فقط.

signal locale_changed(locale: String)

const SUPPORTED: PackedStringArray = ["ar", "en"]
const DEFAULT_LOCALE := "ar"
const SETTING_KEY := "ui/locale"


func _ready() -> void:
	var saved: Variant = SaveSystem.get_setting(SETTING_KEY, DEFAULT_LOCALE)
	apply_locale(str(saved), false)


## يغيّر اللغة. اتجاه الواجهة يتبع اللغة تلقائياً لأن العناصر ترث الاتجاه من النافذة.
func apply_locale(locale: String, persist: bool = true) -> void:
	if not SUPPORTED.has(locale):
		locale = DEFAULT_LOCALE
	TranslationServer.set_locale(locale)
	if persist:
		SaveSystem.set_setting(SETTING_KEY, locale)
	locale_changed.emit(locale)


func current() -> String:
	return TranslationServer.get_locale().substr(0, 2)


func next_locale() -> String:
	var index := SUPPORTED.find(current())
	return SUPPORTED[(index + 1) % SUPPORTED.size()]


func is_rtl() -> bool:
	return TextServerManager.get_primary_interface().is_locale_right_to_left(current())
