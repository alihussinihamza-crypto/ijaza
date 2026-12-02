extends Node
## الموسيقى الرسمية للعبة (autoload باسم MusicPlayer): تُسمع في القائمة والأكاديمية وشاشاتها،
## تخفت حين تبدأ القيادة وتعود حين يرجع اللاعب، ولا تبدأ من أولها عند تبديل المشهد (تتوقف مؤقتاً فقط).
## تتوقف حين يذهب التطبيق إلى الخلفية وتعود معه. القرار 171.
##
## الملف من صاحب المشروع وخارج المستودع العام (.gitignore): على جهاز بناء بلا الملف تعمل اللعبة صامتة
## بلا خطأ. التحويل وطريقة إعادته في docs/DECISIONS.md (القرار 171).

const THEME_PATH := "res://assets/audio/music/theme.ogg"
const FADE_IN_S := 2.5
const FADE_OUT_S := 1.2

## مقدار الموسيقى الآن (0..1) قبل إعداد اللاعب ومسارها.
var gain := 0.0
## التطبيق في الخلفية.
var suspended := false
## كم مرة بدأت من أولها: مرة واحدة في عمر التطبيق، مهما تبدّلت المشاهد.
var starts := 0

var _player := AudioStreamPlayer.new()
## «playing» يصير false حين تتوقف مؤقتاً: لا يُسأل عنه، وإلا بدأت من أولها.
var _started := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioMix.apply_settings()
	GameSettings.changed.connect(func(key: String) -> void:
		if key.begins_with("audio/"):
			AudioMix.apply_settings())
	_player.name = "Theme"
	_player.bus = AudioMix.MUSIC_BUS
	_player.stream = load_theme()
	_player.volume_db = -80.0
	add_child(_player)


## ملف الموسيقى إن وُجد، بحلقة مفعّلة (إعداد الاستيراد لا يُرفع مع الملف). null إن غاب.
static func load_theme() -> AudioStream:
	if not ResourceLoader.exists(THEME_PATH):
		return null
	var stream := load(THEME_PATH) as AudioStream
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	return stream


func available() -> bool:
	return _player.stream != null


func player() -> AudioStreamPlayer:
	return _player


## هل تُسمع الموسيقى مع هذا المشهد؟ نعم إلا في القيادة (والتطبيق في الواجهة والموسيقى غير مطفأة).
func wants_music(scene: Node) -> bool:
	return available() and not suspended and not (scene is DrivingSession) \
		and float(GameSettings.value(AudioMix.MUSIC_SETTING)) > 0.0


func _process(delta: float) -> void:
	update(delta, get_tree().current_scene)


## خطوة: تقرّب المقدار من هدفه وتبدأ أو توقف مؤقتاً. منفصلة عن _process لتناديها الاختبارات.
func update(delta: float, scene: Node) -> void:
	if not available():
		return
	var wanted := wants_music(scene)
	gain = move_toward(gain, 1.0 if wanted else 0.0, delta / (FADE_IN_S if wanted else FADE_OUT_S))
	if wanted and not _started:
		_player.play()
		_started = true
		starts += 1
	if wanted:
		_player.stream_paused = false
	elif gain <= 0.0 and _started:
		_player.stream_paused = true
	var shaped := gain * gain * (3.0 - 2.0 * gain)
	_player.volume_db = AudioMix.level_db("music_db", -2.0) + linear_to_db(maxf(shaped, 0.0001))


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			# في الخلفية: صمت فوري، وتعود بتلاشٍ ناعم حين يرجع اللاعب.
			suspended = true
			gain = 0.0
			if _started:
				_player.stream_paused = true
		NOTIFICATION_APPLICATION_RESUMED:
			suspended = false
