extends Node
## الحفظ المحلي على الجهاز.
## المرحلة 0: إعدادات التطبيق فقط. ملفات اللاعبين (العائلة) تُضاف في المرحلة 6.

const SETTINGS_PATH := "user://settings.cfg"
const SECTION := "settings"

var _cfg := ConfigFile.new()


func _ready() -> void:
	# غياب الملف في أول تشغيل أمر طبيعي.
	var err := _cfg.load(SETTINGS_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		push_warning("SaveSystem: could not read %s (error %d)" % [SETTINGS_PATH, err])


func get_setting(key: String, default: Variant = null) -> Variant:
	return _cfg.get_value(SECTION, key, default)


func set_setting(key: String, value: Variant) -> void:
	_cfg.set_value(SECTION, key, value)
	var err := _cfg.save(SETTINGS_PATH)
	if err != OK:
		push_warning("SaveSystem: could not write %s (error %d)" % [SETTINGS_PATH, err])
