class_name CarAudio
extends Node
## أصوات السيارة: المحرك، المشغّل والإطفاء، طقطقة الإشارة، المنبّه، الإطارات والهواء، الصرير، المطر،
## وأجواء الشارع. كلها حلقات مولَّدة مسبقاً (tools/make_audio.py) في assets/audio/، ومستوياتها
## المقصودة في data/audio.json. لا توليد صوت في كل إطار: هنا أوزان وحدّة ومستويات فقط (القرار 170).
##
## المحرك ست سرعات × طبقتان (أساس وحِمل)، تُسمع منها حلقتان متجاورتان على الأكثر (EngineSound).
## كل تغيير في المستوى أو الحدّة يُنعَّم، فلا طقّة عند تبديل السرعة أو التشغيل أو الإطفاء.

## LawAudio يولّد صفارته ورنينه بهذه الأداة.
const MIX_RATE := 22050
## تنعيم الدورات قبل أن تصل الحدّة: تبديل السرعة ينزل بالدورات فجأة في المحاكاة.
const RPM_SMOOTH_S := 0.06
const LOAD_ATTACK_S := 0.06
const LOAD_RELEASE_S := 0.2
## بعد المفتاح: المشغّل يدير المحرك، ثم يلتقط (تبدأ الحلقات وتعلو الدورات فوق الخمول قليلاً ثم تهدأ).
const START_CATCH_S := 0.5
const START_FADE_S := 0.25
const START_FLARE_RPM := 550.0
const START_FLARE_S := 0.3
## المرجع للسرعات: 100 كم/س للإطارات و 120 للهواء.
const ROAD_REF_MS := 27.8
const WIND_REF_MS := 33.3


## مشغّل حلقة بمستوى مقصود ومقدار يتحرك نحو هدفه بنعومة.
class Voice:
	const QUIET := 0.001
	var player := AudioStreamPlayer.new()
	var rms_db := -18.0
	var level_db := -80.0
	var gain := 0.0
	var target := 0.0
	var attack_s := 0.05
	var release_s := 0.08
	var _fresh := false

	func _init(stream: AudioStream, file_rms_db: float, bus: String) -> void:
		player.stream = stream
		player.bus = bus
		player.volume_db = -80.0
		rms_db = file_rms_db

	func step(delta: float) -> void:
		var tau := attack_s if target > gain else release_s
		gain = lerpf(gain, target, 1.0 - exp(-delta / maxf(tau, 0.001)))
		if target <= 0.0 and gain < QUIET:
			gain = 0.0

	func audible() -> bool:
		return gain > QUIET or target > QUIET

	func start() -> void:
		if player.stream != null and not player.playing:
			player.play()
			_fresh = true

	func stop() -> void:
		if player.playing:
			player.stop()

	## يكتب المستوى في المشغّل. أول إطار بعد البدء يبقى خافتاً حتى يرفعه المحرك تدريجياً لا دفعة.
	func apply() -> void:
		if _fresh:
			player.volume_db = -60.0
			_fresh = false
			return
		player.volume_db = level_db - rms_db + linear_to_db(maxf(gain, 0.00001))

	func run(delta: float) -> void:
		step(delta)
		if audible():
			start()
		else:
			stop()
		apply()


var car: PlayerCar
var engine: EngineSound

var _base: Array[Voice] = []
var _load: Array[Voice] = []
var _road: Voice
var _wind: Voice
var _squeal: Voice
var _rain: Voice
var _street: Voice
var _horn: Voice
var _tick := AudioStreamPlayer.new()
var _starter := AudioStreamPlayer.new()
var _stop := AudioStreamPlayer.new()
var _tick_on: AudioStreamWAV
var _tick_off: AudioStreamWAV

var _lamp_was_on := false
var _raining := false
var _street_level := 0.0
var _night := 0.0
var _rpm := 0.0
var _load_amount := 0.0
var _was_running := false
var _since_start := 10.0


func setup(player_car: PlayerCar) -> void:
	car = player_car
	name = "CarAudio"
	AudioMix.ensure_buses()
	var doc := AudioMix.doc()
	engine = EngineSound.new(doc)
	for layer: Dictionary in doc.get("engine", {}).get("layers", []):
		var frames := int(layer.get("cycle_samples", 0)) * int(layer.get("cycles", 0))
		for kind: String in ["base", "load"]:
			var info: Dictionary = layer.get(kind, {})
			var voice := Voice.new(AudioMix.stream(str(info.get("file", "")), true, frames), float(info.get("rms_db", -18.0)), AudioMix.EFFECTS_BUS)
			voice.attack_s = 0.04
			voice.release_s = 0.06
			(_base if kind == "base" else _load).append(voice)
	_road = _voice("road")
	_wind = _voice("wind")
	_squeal = _voice("squeal")
	_squeal.attack_s = 0.08
	_squeal.release_s = 0.15
	_rain = _voice("rain")
	_rain.attack_s = 1.5
	_rain.release_s = 1.5
	_street = _voice("street")
	_street.attack_s = 1.2
	_street.release_s = 1.2
	_horn = _voice("horn")
	_horn.attack_s = 0.012
	_horn.release_s = 0.05
	_horn.level_db = AudioMix.level_db("horn_db")
	_tick_on = AudioMix.sound("tick_on")
	_tick_off = AudioMix.sound("tick_off")
	_tick.volume_db = AudioMix.level_db("tick_peak_db") - float(AudioMix.doc().get("sounds", {}).get("tick_on", {}).get("peak_db", -1.5))
	_starter.stream = AudioMix.sound("starter")
	_starter.volume_db = AudioMix.level_db("starter_db") - AudioMix.sound_rms_db("starter")
	_stop.stream = AudioMix.sound("stop")
	_stop.volume_db = AudioMix.level_db("stop_db") - AudioMix.sound_rms_db("stop")
	for player: AudioStreamPlayer in [_tick, _starter, _stop]:
		player.bus = AudioMix.EFFECTS_BUS
		add_child(player)
	for voice: Voice in voices():
		add_child(voice.player)
	_was_running = car.drivetrain.engine_running
	_rpm = car.drivetrain.rpm


func _voice(sound_id: String) -> Voice:
	return Voice.new(AudioMix.sound(sound_id), AudioMix.sound_rms_db(sound_id), AudioMix.EFFECTS_BUS)


## كل الحلقات (للاختبارات ولإضافتها إلى الشجرة).
func voices() -> Array[Voice]:
	var all: Array[Voice] = []
	all.append_array(_base)
	all.append_array(_load)
	all.append_array([_road, _wind, _squeal, _rain, _street, _horn])
	return all


## الطقس والمكان من الجلسة: مطر، ومقدار ضجيج الشارع حول السيارة (0 ساحة أو طريق مفتوح، 1 مركز المدينة)،
## ومقدار الليل (0..1): الشارع ليلاً أهدأ.
func set_surroundings(raining: bool, street_level: float, night: float = 0.0) -> void:
	_raining = raining
	_street_level = clampf(street_level, 0.0, 1.0)
	_night = clampf(night, 0.0, 1.0)


func _process(delta: float) -> void:
	if car == null:
		return
	update(delta)


## خطوة واحدة: تقرأ السيارة وتضبط الأصوات. منفصلة عن _process لتناديها الاختبارات بزمن معلوم.
func update(delta: float) -> void:
	_update_engine(delta)
	_update_tick()
	_horn.target = 1.0 if car.controls.horn else 0.0
	_horn.run(delta)

	var speed := absf(car.forward_speed)
	var window := AudioMix.level_db("window_open_db", 6.0) if car.controls.window_open else 0.0
	_road.level_db = AudioMix.level_db("road_db")
	_road.target = pow(clampf(speed / ROAD_REF_MS, 0.0, 1.4), 1.2)
	_road.player.pitch_scale = 0.8 + 0.4 * clampf(speed / ROAD_REF_MS, 0.0, 1.0)
	_road.run(delta)
	_wind.level_db = AudioMix.level_db("wind_db") + window
	_wind.target = pow(clampf(speed / WIND_REF_MS, 0.0, 1.3), 2.0)
	_wind.player.pitch_scale = 0.9 + 0.2 * clampf(speed / WIND_REF_MS, 0.0, 1.0)
	_wind.run(delta)
	# الانزلاق الجانبي: سرعة السيارة على محورها العرضي.
	var sideways := absf(car.linear_velocity.dot(car.global_basis.x))
	_squeal.level_db = AudioMix.level_db("squeal_db")
	_squeal.target = clampf((sideways - 1.6) / 3.0, 0.0, 1.0) if speed > 4.0 else 0.0
	_squeal.run(delta)
	_rain.level_db = AudioMix.level_db("rain_db") + window * 0.7
	_rain.target = 1.0 if _raining else 0.0
	_rain.run(delta)
	_street.level_db = street_level_db(_street_level, _night) + window
	_street.target = 1.0 if _street_level > 0.0 else 0.0
	_street.run(delta)


## مستوى أجواء الشارع: مركز المدينة نهاراً هو الأعلى، والحي أخفض بقدر مقداره، والليل أهدأ.
static func street_level_db(street_level: float, night: float) -> float:
	return AudioMix.level_db("street_db", -44.0) + linear_to_db(maxf(street_level, 0.0001)) \
		+ AudioMix.level_db("street_night_db", -6.0) * clampf(night, 0.0, 1.0)


func _update_engine(delta: float) -> void:
	var train := car.drivetrain
	var running := train.engine_running
	if running and not _was_running:
		_since_start = 0.0
		if _starter.stream != null:
			_starter.play()
	elif not running and _was_running and _rpm > 300.0 and _stop.stream != null:
		_stop.play()
	_was_running = running
	_since_start += delta

	_rpm = lerpf(_rpm, train.rpm, 1.0 - exp(-delta / RPM_SMOOTH_S))
	var throttle := clampf(car.input.throttle, 0.0, 1.0) if running else 0.0
	var tau := LOAD_ATTACK_S if throttle > _load_amount else LOAD_RELEASE_S
	_load_amount = lerpf(_load_amount, throttle, 1.0 - exp(-delta / tau))

	var envelope := EngineSound.spin_gain(_rpm)
	var heard_rpm := _rpm
	if running:
		# بعد المفتاح: صامت حتى يلتقط، ثم يعلو وترتفع الدورات قليلاً فوق الخمول وتهدأ (بلا قطع: الزيادة تخمد وحدها).
		envelope *= smoothstep(START_CATCH_S, START_CATCH_S + START_FADE_S, _since_start)
		var after := maxf(_since_start - START_CATCH_S, 0.0) / START_FLARE_S
		heard_rpm += START_FLARE_RPM * after * after * exp(2.0 - 2.0 * after)
	set_engine_state(heard_rpm, _load_amount, envelope)
	for i in _base.size():
		_base[i].step(delta)
		_load[i].step(delta)
		if _base[i].audible() or _load[i].audible():
			# الطبقتان تبدآن معاً في الإطار نفسه: نبضاتهما من الأحداث نفسها فتبقيان متزامنتين.
			_base[i].start()
			_load[i].start()
		else:
			_base[i].stop()
			_load[i].stop()
		_base[i].apply()
		_load[i].apply()


## يضبط أهداف حلقات المحرك ومستوياتها وحدّتها لهذه الدورات والحِمل. envelope: مقدار المحرك كله.
func set_engine_state(rpm: float, load: float, envelope: float) -> void:
	var weights := engine.weights(rpm)
	var base_db := engine.base_level_db(rpm, load)
	var load_db := engine.load_level_db(rpm, load)
	for i in _base.size():
		var pitch := engine.pitch(i, rpm)
		_base[i].target = weights[i] * envelope
		_base[i].level_db = base_db
		_load[i].target = weights[i] * envelope
		_load[i].level_db = load_db
		_base[i].player.pitch_scale = pitch
		_load[i].player.pitch_scale = pitch


func _update_tick() -> void:
	var lamp_on := car.controls.is_indicating() and car.controls.blink_phase_on()
	if lamp_on != _lamp_was_on and car.controls.is_indicating():
		_tick.stream = _tick_on if lamp_on else _tick_off
		if _tick.stream != null:
			_tick.play()
	_lamp_was_on = lamp_on


func engine_voices() -> Array[Voice]:
	var all: Array[Voice] = []
	all.append_array(_base)
	all.append_array(_load)
	return all


func street_voice() -> Voice:
	return _street


## صوت قصير مولَّد بالكود (LawAudio): عيّنات بين -1 و 1 إلى موجة 16 بت.
static func to_stream(samples: PackedFloat32Array, looped: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = bytes
	if looped:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream
