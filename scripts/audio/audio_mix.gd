class_name AudioMix
extends RefCounted
## مسارا الصوت وإعداداتهما: «الموسيقى» و«المؤثرات» (كل ما عداها)، وكلاهما يصب في Master.
## اللاعب يختار لكل منهما مستوى من VOLUME_LEVELS في القائمة وقائمة الإيقاف (GameSettings).
## الأصوات المولَّدة تُقرأ من data/audio.json: ملفها، ومستوى تشغيلها المقصود بعد طرح RMS الملف.

const MUSIC_BUS := "Music"
const EFFECTS_BUS := "Effects"
const AUDIO_DIR := "res://assets/audio/"
const MUSIC_SETTING := "audio/music"
const EFFECTS_SETTING := "audio/effects"
## مستويات اللاعب (مقدار خطي): 100%، 50% (-6 dB)، 25% (-12 dB)، صامت.
const VOLUME_LEVELS: Array[float] = [1.0, 0.5, 0.25, 0.0]

static var _streams: Dictionary = {}


## ينشئ المسارين إن لم يكونا. يُنادى من MusicPlayer عند الإقلاع ومن كل من يشغّل صوتاً.
static func ensure_buses() -> void:
	for bus: String in [MUSIC_BUS, EFFECTS_BUS]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, "Master")


## يطبّق إعدادات اللاعب على المسارين.
static func apply_settings() -> void:
	ensure_buses()
	_set_bus_level(MUSIC_BUS, float(GameSettings.value(MUSIC_SETTING)))
	_set_bus_level(EFFECTS_BUS, float(GameSettings.value(EFFECTS_SETTING)))


static func _set_bus_level(bus: String, amount: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(index, amount <= 0.0)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(amount, 0.0001)))


## المستوى التالي في الدورة (100% ثم 50% ثم 25% ثم صامت ثم 100%).
static func next_level(current: float) -> float:
	var index := 0
	for i in VOLUME_LEVELS.size():
		if is_equal_approx(VOLUME_LEVELS[i], current):
			index = i
	return VOLUME_LEVELS[(index + 1) % VOLUME_LEVELS.size()]


static func doc() -> Dictionary:
	return ContentDB.get_doc("audio")


static func level_db(key: String, fallback: float = -20.0) -> float:
	return float(doc().get("levels", {}).get(key, fallback))


## صوت مولَّد باسمه في data/audio.json (sounds)، بحلقته مضبوطة إن كان حلقة. null إن غاب ملفه.
static func sound(sound_id: String) -> AudioStreamWAV:
	var info: Dictionary = doc().get("sounds", {}).get(sound_id, {})
	if info.is_empty():
		return null
	return stream(str(info.get("file", "")), bool(info.get("loop", false)), int(round(float(info.get("seconds", 0.0)) * float(info.get("rate", 0)))))


## RMS ملف الصوت بالديسيبل كما قاسه المولِّد: volume_db = المستوى المقصود - هذا.
static func sound_rms_db(sound_id: String) -> float:
	return float(doc().get("sounds", {}).get(sound_id, {}).get("rms_db", -18.0))


static func stream(file_name: String, loop: bool, frames: int) -> AudioStreamWAV:
	if file_name.is_empty():
		return null
	if _streams.has(file_name):
		return _streams[file_name]
	var path := AUDIO_DIR + file_name
	if not ResourceLoader.exists(path):
		push_warning("AudioMix: missing %s (run tools/make_audio.py)" % path)
		return null
	var loaded := load(path) as AudioStreamWAV
	if loaded != null and loop:
		# الحلقة تُضبط هنا لا في إعداد الاستيراد وحده: الملف كله حلقة، بلا مزج عند الالتحام.
		loaded.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loaded.loop_begin = 0
		if frames > 0:
			loaded.loop_end = frames
	_streams[file_name] = loaded
	return loaded
