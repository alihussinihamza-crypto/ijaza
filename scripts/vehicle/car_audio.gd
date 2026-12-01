class_name CarAudio
extends Node
## أصوات السيارة المؤقتة: محرك تتغير حدّته مع الدورات، طقطقة الإشارة، والمنبّه.
## تُولَّد الموجات بالكود عند البدء، فلا ملفات صوتية ولا حقوق. تُستبدل بتسجيلات حقيقية في المرحلة 5.

const MIX_RATE := 22050
const ENGINE_BASE_RPM := 1000.0
const ENGINE_MIN_PITCH := 0.55
const ENGINE_MAX_PITCH := 6.5
## توافقيات كثيرة مع إبراز 150 إلى 700 هرتز: سماعة الهاتف لا تُسمِع ما دون 150 هرتز تقريباً،
## والنبضة الأساسية للمحرك عند الخمول نحو 30 هرتز فقط.
const ENGINE_HARMONICS := 28
const ENGINE_FORMANT_HZ := 320.0

var car: PlayerCar

var _engine := AudioStreamPlayer.new()
var _tick := AudioStreamPlayer.new()
var _horn := AudioStreamPlayer.new()
var _lamp_was_on := false
## ضجيج الطريق والهواء (يعلو مع السرعة)، صرير الإطارات (حين تنزلق جانباً)، المطر، وأجواء الشارع.
var _road := AudioStreamPlayer.new()
var _squeal := AudioStreamPlayer.new()
var _rain := AudioStreamPlayer.new()
var _street := AudioStreamPlayer.new()
var _raining := false
var _street_level := 0.0

## الحلقات المولَّدة تُحسب مرة واحدة في عمر التطبيق: توليدها يأخذ من زمن التحميل.
static var _loops: Dictionary = {}


func setup(player_car: PlayerCar) -> void:
	car = player_car
	name = "CarAudio"
	_engine.stream = make_engine_loop()
	_engine.volume_db = -14.0
	_tick.stream = make_tick()
	_tick.volume_db = -8.0
	_horn.stream = make_horn_loop()
	_horn.volume_db = -9.0
	_road.stream = noise_loop("road", 90.0, 900.0)
	_squeal.stream = noise_loop("squeal", 1100.0, 2600.0, 1500.0)
	_rain.stream = noise_loop("rain", 1800.0, 9000.0)
	_street.stream = noise_loop("street", 60.0, 420.0)
	for player: AudioStreamPlayer in [_engine, _tick, _horn, _road, _squeal, _rain, _street]:
		add_child(player)


## الطقس والمكان من الجلسة: مطر، ومقدار ضجيج الشارع حول السيارة (0 ساحة فارغة، 1 مركز المدينة).
func set_surroundings(raining: bool, street_level: float) -> void:
	_raining = raining
	_street_level = clampf(street_level, 0.0, 1.0)


func _process(_delta: float) -> void:
	if car == null:
		return
	var train := car.drivetrain
	if train.engine_running or train.rpm > 150.0:
		if not _engine.playing:
			_engine.play()
		_engine.pitch_scale = clampf(train.rpm / ENGINE_BASE_RPM, ENGINE_MIN_PITCH, ENGINE_MAX_PITCH)
		_engine.volume_db = -16.0 + 7.0 * car.input.throttle
	elif _engine.playing:
		_engine.stop()

	var lamp_on := car.controls.is_indicating() and car.controls.blink_phase_on()
	if lamp_on != _lamp_was_on and car.controls.is_indicating():
		_tick.pitch_scale = 1.0 if lamp_on else 0.8
		_tick.play()
	_lamp_was_on = lamp_on

	if car.controls.horn and not _horn.playing:
		_horn.play()
	elif not car.controls.horn and _horn.playing:
		_horn.stop()

	var speed := absf(car.forward_speed)
	_fade(_road, clampf(speed / 30.0, 0.0, 1.0), -34.0, -15.0)
	_road.pitch_scale = 0.7 + 0.6 * clampf(speed / 30.0, 0.0, 1.0)
	# الانزلاق الجانبي: سرعة السيارة على محورها العرضي.
	var sideways := absf(car.linear_velocity.dot(car.global_basis.x))
	_fade(_squeal, clampf((sideways - 1.6) / 3.0, 0.0, 1.0) if speed > 4.0 else 0.0, -30.0, -11.0)
	_fade(_rain, 1.0 if _raining else 0.0, -30.0, -17.0)
	_fade(_street, _street_level, -36.0, -22.0)


## يشغّل الحلقة بمقدار 0..1 بين صوتين بالديسيبل، ويوقفها عند الصفر.
func _fade(player: AudioStreamPlayer, amount: float, quiet_db: float, loud_db: float) -> void:
	if amount <= 0.01:
		if player.playing:
			player.stop()
		return
	if not player.playing:
		player.play()
	player.volume_db = lerpf(quiet_db, loud_db, amount)


## حلقة ضجيج بين ترددين (مرشّحان بقطب واحد)، وطرفاها ممزوجان فلا يُسمع موضع الالتحام.
## tone_hz: نغمة تُضاف للصرير. تُحفظ باسمها فلا تُحسب مرتين.
static func noise_loop(id: String, low_hz: float, high_hz: float, tone_hz: float = 0.0) -> AudioStreamWAV:
	if _loops.has(id):
		return _loops[id]
	var frames := int(MIX_RATE * 1.4)
	var blend := int(MIX_RATE * 0.15)
	var raw := PackedFloat32Array()
	raw.resize(frames + blend)
	var random := RandomNumberGenerator.new()
	random.seed = hash(id)
	var low_pass := 0.0
	var high_pass := 0.0
	var keep_low := exp(-TAU * high_hz / MIX_RATE)
	var keep_high := exp(-TAU * low_hz / MIX_RATE)
	var peak := 0.001
	for i in frames + blend:
		var white := random.randf_range(-1.0, 1.0)
		low_pass = low_pass * keep_low + white * (1.0 - keep_low)
		high_pass = high_pass * keep_high + low_pass * (1.0 - keep_high)
		var value := low_pass - high_pass
		if tone_hz > 0.0:
			value = value * 0.6 + 0.25 * sin(TAU * tone_hz * i / MIX_RATE) * (0.6 + 0.4 * sin(TAU * 7.0 * i / MIX_RATE))
		raw[i] = value
		peak = maxf(peak, absf(value))
	var samples := PackedFloat32Array()
	samples.resize(frames)
	for i in frames:
		var value := raw[i]
		if i < blend:
			var mix := float(i) / blend
			value = raw[i] * mix + raw[frames + i] * (1.0 - mix)
		samples[i] = value / peak * 0.8
	var stream := to_stream(samples, true)
	_loops[id] = stream
	return stream


## حلقة محرك عند 1000 دورة: نبضات احتراق لأربع أسطوانات مع توافقياتها.
static func make_engine_loop() -> AudioStreamWAV:
	var firing_hz := ENGINE_BASE_RPM / 60.0 * 2.0
	var cycles := 8
	var frames := int(MIX_RATE * cycles / firing_hz)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var weights := PackedFloat32Array()
	var offsets := PackedFloat32Array()
	for harmonic in range(1, ENGINE_HARMONICS + 1):
		var octaves := log(harmonic * firing_hz / ENGINE_FORMANT_HZ)
		weights.append((0.3 + exp(-octaves * octaves / 0.9)) / pow(harmonic, 0.5))
		# أطوار متباعدة ثابتة حتى لا تتراكم القمم في نبضة حادة واحدة.
		offsets.append(fmod(harmonic * harmonic * 0.37, 1.0) * TAU)
	var peak := 0.0
	for i in frames:
		var phase := float(i) / frames * cycles
		var value := 0.0
		for index in ENGINE_HARMONICS:
			value += weights[index] * sin(TAU * phase * (index + 1) + offsets[index])
		# خشونة خفيفة تختلف بين نبضة وأخرى حتى لا يبدو الصوت نغمة صافية.
		value *= 1.0 + 0.18 * sin(TAU * phase * 0.5) + 0.08 * sin(TAU * phase * 0.25)
		samples[i] = value
		peak = maxf(peak, absf(value))
	for i in frames:
		samples[i] = samples[i] / peak * 0.8
	return to_stream(samples, true)


static func make_tick() -> AudioStreamWAV:
	var frames := int(MIX_RATE * 0.03)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	for i in frames:
		var fade := 1.0 - float(i) / frames
		samples[i] = sin(TAU * 1900.0 * i / MIX_RATE) * fade * fade * 0.7
	return to_stream(samples, false)


## منبّه بنغمتين معاً.
static func make_horn_loop() -> AudioStreamWAV:
	var frames := int(MIX_RATE * 0.2)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	for i in frames:
		var time := float(i) / MIX_RATE
		var value := 0.0
		for tone: float in [400.0, 500.0]:
			value += sin(TAU * tone * time) + 0.4 * sin(TAU * tone * 2.0 * time) + 0.2 * sin(TAU * tone * 3.0 * time)
		samples[i] = value * 0.2
	return to_stream(samples, true)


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
